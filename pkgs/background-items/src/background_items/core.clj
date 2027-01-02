(ns background-items.core
  "Pure functional core for background-items reconciliation: config parsing,
   path/name validation, command-output parsers, desired-vs-observed diffing,
   action planning, CLI argument parsing, and human/JSON rendering."
  (:require
    [clojure.set :as set]
    [clojure.string :as str]))

;; --- Path and name validation ----------------------------------------------

(defn safe-path?
  "Returns true when path is absolute, at least two levels below `/`, and free
   of `.`, `..`, or empty components."
  [p]
  (and (string? p)
       (str/starts-with? p "/")
       (let [parts (rest (str/split p #"/" -1))]
         (and (>= (count parts) 2)
              (every? (fn [seg]
                        (and (not (str/blank? seg))
                             (not= "." seg)
                             (not= ".." seg)))
                      parts)))))

(defn valid-launcher-name?
  "Returns true when name is a plain, non-hidden filename without path
   separators or newlines."
  [n]
  (and (string? n)
       (not (str/blank? n))
       (not= "." n)
       (not= ".." n)
       (not (str/starts-with? n "."))
       (not (str/includes? n "/"))
       (not (str/includes? n "\n"))))

(defn strip-trailing-slashes
  [s]
  (if (string? s)
    (str/replace s #"/+$" "")
    ""))

(defn parse-lines
  "Splits text into non-empty lines."
  [text]
  (if (str/blank? text)
    []
    (->> (str/split-lines text)
         (remove str/blank?)
         vec)))

;; --- Command-output parsers ------------------------------------------------

(defn parse-disabled-labels
  "Parses `launchctl print-disabled DOMAIN` output into a set of disabled
   labels. Handles both macOS 14+ (`=> disabled`) and older (`=> true`)."
  [output]
  (if (str/blank? output)
    #{}
    (->> (str/split-lines output)
         (keep (fn [line]
                 (when-let [[_ label] (re-matches #"^\s*\"([^\"]+)\"\s*=>\s*(?:disabled|true)\s*$" line)]
                   label)))
         set)))

(defn parse-btm-identifiers
  "Parses `sfltool dumpbtm` output into a set of clean identifiers, dropping
   numeric type prefixes (e.g. `2.com.foo`) and `Unknown` entries."
  [output]
  (if (str/blank? output)
    #{}
    (->> (str/split-lines output)
         (keep (fn [line]
                 (when-let [[_ raw] (re-matches #"^\s*Identifier:\s*(.+)$" line)]
                   (let [cleaned (-> raw
                                     (str/replace #"^[0-9]+\." "")
                                     str/trimr)]
                     (when (and (not (str/blank? cleaned))
                                (not (str/starts-with? cleaned "Unknown")))
                       cleaned)))))
         set)))

;; --- Domain targeting ------------------------------------------------------

(defn domain-target
  "Resolves a logical domain (`\"system\"` or `\"gui\"`) and uid to a launchctl
   domain target."
  [domain uid]
  (case domain
    "system" {:ok "system"}
    "gui" {:ok (str "gui/" uid)}
    {:error (str "unknown domain: " domain)}))

;; --- Pure launchd item diff & plan -----------------------------------------

(defn diff-item
  "Computes drift problems, ordered reconciliation actions, and warnings for a
   single configured item against its observed state."
  [{:keys [label state domain plists extraPaths]} target
   {:keys [loaded? disabled? existing-plists existing-extra-paths]}]
  (let [existing-plists (vec (or existing-plists []))
        existing-extra-set (set (or existing-extra-paths []))]
    (case state
      "on"
      (let [problems (cond-> []
                       disabled? (conj "disabled")
                       (and (seq existing-plists) (not loaded?)) (conj "not loaded"))
            actions (cond-> [{:op :launchctl-enable
                              :domain target
                              :label label}]
                      (and (seq existing-plists) (not loaded?))
                      (conj {:op :launchctl-bootstrap
                             :domain target
                             :label label
                             :plist (first existing-plists)}))]
        {:label label
         :domain domain
         :target target
         :state state
         :problems problems
         :actions actions
         :warnings []})

      "off"
      (let [problems (cond-> []
                       (not disabled?) (conj "not disabled")
                       loaded? (conj "loaded"))
            actions (cond-> [{:op :launchctl-disable
                              :domain target
                              :label label}]
                      loaded?
                      (conj {:op :launchctl-bootout
                             :domain target
                             :label label}))]
        {:label label
         :domain domain
         :target target
         :state state
         :problems problems
         :actions actions
         :warnings []})

      "absent"
      (let [existing-all (concat existing-plists
                                 (filter existing-extra-set (or extraPaths [])))
            problems (into (if loaded? ["loaded"] [])
                           (map #(str % " exists") existing-all))
            bootout-actions (if loaded?
                              [{:op :launchctl-bootout
                                :domain target
                                :label label}]
                              [])
            plist-actions (mapv (fn [p]
                                  {:op :remove-file
                                   :label label
                                   :path p})
                                existing-plists)
            extra-analysis (reduce
                             (fn [{:keys [actions warnings]} p]
                               (cond
                                 (not (safe-path? p))
                                 {:actions actions
                                  :warnings (conj warnings (str label ": refusing to remove unsafe path: " p))}

                                 (contains? existing-extra-set p)
                                 {:actions (conj actions {:op :remove-tree
                                                          :label label
                                                          :path p})
                                  :warnings warnings}

                                 :else
                                 {:actions actions
                                  :warnings warnings}))
                             {:actions [] :warnings []}
                             (or extraPaths []))]
        {:label label
         :domain domain
         :target target
         :state state
         :problems problems
         :actions (vec (concat bootout-actions plist-actions (:actions extra-analysis)))
         :warnings (:warnings extra-analysis)})

      {:label label
       :domain domain
       :target target
       :state state
       :problems []
       :actions []
       :warnings [(str label ": unknown state: " state)]})))

(defn plan-items
  "Computes the full reconciliation plan across configured items (optionally
   filtered to a single desired state such as `\"absent\"`)."
  [{:keys [items]} uid observed-by-label & {:keys [only-state]}]
  (reduce
    (fn [acc {:keys [label state domain] :as item}]
      (if (or (str/blank? label)
              (and only-state (not= state only-state)))
        acc
        (let [{:keys [ok error]} (domain-target domain uid)]
          (if error
            (update acc :warnings conj error)
            (let [obs (get observed-by-label label {})
                  res (diff-item item ok obs)]
              (-> acc
                  (update :items conj res)
                  (update :actions into (:actions res))
                  (update :warnings into (:warnings res))
                  (update :drifted? #(or % (boolean (seq (:problems res)))))))))))
    {:items [] :actions [] :warnings [] :drifted? false}
    (or items [])))

(defn plan-check
  "Computes the check report comparing configured items against observed state
   and listing untracked identifiers."
  [config uid {:keys [items-observed dir-plist-labels btm-identifiers btm-included?]}]
  (let [plan (plan-items config uid items-observed)
        drifted (->> (:items plan)
                     (filter (comp seq :problems))
                     (mapv #(select-keys % [:label :domain :state :problems])))
        listed-set (set (keep :label (:items config)))
        untracked (->> (set/union (set dir-plist-labels) (set btm-identifiers))
                       (remove listed-set)
                       sort
                       vec)]
    {:drifted? (boolean (seq drifted))
     :drifted drifted
     :untracked untracked
     :btm-included? (boolean btm-included?)
     :warnings (:warnings plan)}))

;; --- Pure Open-at-Login planning -------------------------------------------

(defn plan-login-items
  "Plans Open-at-Login additions and removals without mutating any login item
   this tool did not add."
  [{:keys [desired previous-added current existing-paths]}]
  (let [desired-clean (->> desired (map strip-trailing-slashes) (remove str/blank?) vec)
        prev-clean (->> previous-added (map strip-trailing-slashes) (remove str/blank?) vec)
        current-set (->> current (map strip-trailing-slashes) (remove str/blank?) set)
        existing-set (->> existing-paths (map strip-trailing-slashes) (remove str/blank?) set)
        desired-set (set desired-clean)]
    (if (and (empty? desired-clean) (empty? prev-clean))
      {:noop? true
       :actions []
       :warnings []
       :desired desired-clean
       :previous-added prev-clean}
      (let [{:keys [actions warnings]}
            (reduce
              (fn [{:keys [actions warnings]} p]
                (cond
                  (contains? current-set p)
                  {:actions actions :warnings warnings}

                  (not (contains? existing-set p))
                  {:actions actions
                   :warnings (conj warnings (str "open at login: " p " does not exist; skipping"))}

                  :else
                  {:actions (conj actions {:op :login-item-add :path p})
                   :warnings warnings}))
              {:actions [] :warnings []}
              desired-clean)
            remove-actions
            (->> prev-clean
                 (remove desired-set)
                 (filter current-set)
                 (mapv (fn [p] {:op :login-item-remove :path p})))]
        {:noop? false
         :actions (into actions remove-actions)
         :warnings warnings
         :desired desired-clean
         :previous-added prev-clean}))))

(defn finalize-login-items-state
  "Computes the exact list of paths to persist in `loginItemsState` after
   executing the planned add/remove operations."
  [{:keys [desired previous-added current added-ok remove-failed]}]
  (let [desired-clean (->> desired (map strip-trailing-slashes) (remove str/blank?) vec)
        prev-clean (->> previous-added (map strip-trailing-slashes) (remove str/blank?) vec)
        current-set (->> current (map strip-trailing-slashes) set)
        prev-set (set prev-clean)
        desired-set (set desired-clean)
        added-ok-set (set added-ok)
        remove-failed-set (set remove-failed)
        kept-desired (filter (fn [p]
                               (or (and (contains? current-set p) (contains? prev-set p))
                                   (contains? added-ok-set p)))
                             desired-clean)
        kept-failed (filter (fn [p]
                              (and (not (contains? desired-set p))
                                   (contains? remove-failed-set p)))
                            prev-clean)]
    (->> (concat kept-desired kept-failed)
         distinct
         vec)))

;; --- Pure launcher installation planning -----------------------------------

(defn plan-launchers
  "Computes the deterministic install/prune/manifest plan for `install-launchers`."
  [{:keys [dir source names previous-manifest manifest-exists? dir-is-symlink?]}]
  (cond
    (or (str/blank? dir) (str/blank? source))
    {:error "install-launchers needs --dir and --source"
     :exit-code 2}

    dir-is-symlink?
    {:error (str dir " is a symlink; not installing launchers")
     :exit-code 1}

    (and (empty? names) (not manifest-exists?))
    {:noop? true
     :actions []}

    :else
    (if-let [bad (first (remove valid-launcher-name? names))]
      {:error (str "invalid launcher name: " bad)
       :exit-code 1}
      (let [manifest-path (str dir "/.managed-by-background-items")
            names-vec (vec names)
            names-set (set names-vec)
            install-actions (mapv (fn [n]
                                    {:op :install-launcher
                                     :dir dir
                                     :source source
                                     :name n
                                     :path (str dir "/" n)})
                                  names-vec)
            remove-actions (->> previous-manifest
                                (filter valid-launcher-name?)
                                (remove names-set)
                                (mapv (fn [old]
                                        {:op :remove-launcher
                                         :dir dir
                                         :name old
                                         :path (str dir "/" old)})))
            manifest-action (if (empty? names-vec)
                              {:op :remove-manifest :path manifest-path}
                              {:op :write-manifest :path manifest-path :names names-vec})]
        {:noop? false
         :actions (vec (concat [{:op :ensure-dir :path dir}]
                               install-actions
                               remove-actions
                               [manifest-action]))}))))

;; --- Pure CLI argument parser ----------------------------------------------

(def usage-text
  (str/join
    "\n"
    ["Usage: background-items [--config FILE] [--dry-run] [--json] COMMAND"
     ""
     "Commands:"
     "  --check, check     Report listed launchd jobs whose state differs from the"
     "                     configuration (exit 1 if any), then, for information"
     "                     only, the jobs the configuration does not list. Run with"
     "                     sudo to include the Background Task Management database"
     "                     (sfltool dumpbtm) in the untracked list."
     "  apply              Bring every listed job to its state and update the"
     "                     Open-at-Login list (run as root, by activation)."
     "  cleanup            Re-run only the \"absent\" removals (run as root, by the"
     "                     WatchPaths job)."
     "  login-items        Update the Open-at-Login list (run as the user, in the"
     "                     user's GUI session)."
     "  install-launchers --dir DIR --source FILE [NAME...]"
     "                     Copy FILE to DIR/NAME for each NAME, and remove the"
     "                     names an earlier run installed that are no longer listed."
     ""
     "Options:"
     "  --config FILE      Path to JSON config (default: $BACKGROUND_ITEMS_CONFIG or"
     "                     /etc/background-items/config.json)."
     "  --dry-run          Compute and print the reconciliation plan without mutating."
     "  --json             Emit structured JSON output."
     "  -h, --help         Show this help text."]))

(defn- parse-install-launchers-args
  [args state]
  (loop [remaining args
         opts state]
    (if (empty? remaining)
      opts
      (let [[arg & more] remaining]
        (case arg
          "--dir" (if (seq more)
                    (recur (rest more) (assoc opts :dir (first more)))
                    (assoc opts :error "missing value for --dir" :exit-code 2))
          "--source" (if (seq more)
                       (recur (rest more) (assoc opts :source (first more)))
                       (assoc opts :error "missing value for --source" :exit-code 2))
          "--dry-run" (recur more (assoc opts :dry-run? true))
          "--json" (recur more (assoc opts :json? true))
          "--" (assoc opts :names (vec more))
          (if (str/starts-with? arg "-")
            (assoc opts :error (str "unknown option: " arg) :exit-code 2)
            (assoc opts :names (vec remaining))))))))

(defn parse-args
  "Parses CLI arguments into a structured command map."
  [args default-config]
  (loop [remaining (vec args)
         opts {:config default-config
               :dry-run? false
               :json? false
               :command nil}]
    (if (empty? remaining)
      (if (:command opts)
        opts
        (assoc opts :error :usage :exit-code 2))
      (let [[arg & more] remaining]
        (cond
          (or (= arg "-h") (= arg "--help"))
          {:command :help :exit-code 0}

          (= arg "--config")
          (if (seq more)
            (recur (rest more) (assoc opts :config (first more)))
            (assoc opts :error "missing value for --config" :exit-code 2))

          (= arg "--dry-run")
          (recur more (assoc opts :dry-run? true))

          (= arg "--json")
          (recur more (assoc opts :json? true))

          (nil? (:command opts))
          (case arg
            ("--check" "check") (recur more (assoc opts :command :check))
            "apply" (recur more (assoc opts :command :apply))
            "cleanup" (recur more (assoc opts :command :cleanup))
            "login-items" (recur more (assoc opts :command :login-items))
            "install-launchers" (parse-install-launchers-args more (assoc opts :command :install-launchers :names []))
            (assoc opts :error :usage :exit-code 2))

          :else
          (assoc opts :error :usage :exit-code 2))))))

;; --- Pure human-readable formatters ----------------------------------------

(defn format-check-text
  "Formats a check report as human-readable text."
  [{:keys [drifted untracked btm-included?]}]
  (let [drifted-lines (if (seq drifted)
                        (map (fn [{:keys [label domain state problems]}]
                               (format "  %s (%s, want %s): %s"
                                       label domain state (str/join ", " problems)))
                             drifted)
                        ["  (none)"])
        untracked-lines (if (seq untracked)
                          (map #(str "  " %) untracked)
                          ["  (none)"])
        btm-note (when-not btm-included?
                   ["  (run with sudo to include the Background Task Management database)"])]
    (str/join
      "\n"
      (concat ["Listed items whose state differs from the configuration:"]
              drifted-lines
              ["" "Untracked (not in services.background-items.items; informational):"]
              untracked-lines
              btm-note))))

(defn format-action-line
  "Formats a single typed reconciliation action for dry-run preview."
  [{:keys [op domain label plist path name]}]
  (case op
    :launchctl-enable (format "  enable %s/%s" domain label)
    :launchctl-bootstrap (format "  bootstrap %s %s" domain plist)
    :launchctl-disable (format "  disable %s/%s" domain label)
    :launchctl-bootout (format "  bootout %s/%s" domain label)
    :remove-file (format "  remove-file %s (%s)" path label)
    :remove-tree (format "  remove-tree %s (%s)" path label)
    :login-item-add (format "  login-item-add %s" path)
    :login-item-remove (format "  login-item-remove %s" path)
    :ensure-dir (format "  ensure-dir %s" path)
    :install-launcher (format "  install-launcher %s -> %s" name path)
    :remove-launcher (format "  remove-launcher %s" path)
    :write-manifest (format "  write-manifest %s" path)
    :remove-manifest (format "  remove-manifest %s" path)
    (format "  %s" (clojure.core/name op))))

(defn format-dry-run-text
  "Formats a dry-run action plan as human-readable text."
  [command actions]
  (str/join
    "\n"
    (into [(format "Dry-run plan (%s):" (name command))]
          (if (seq actions)
            (map format-action-line actions)
            ["  (no actions)"]))))
