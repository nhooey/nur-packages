(ns background-items.shell
  "Thin effectful shell around `background-items.core`: reads config, observes
   launchd/filesystem/System Events state, executes planned actions, and
   renders text or JSON output."
  (:require
    [babashka.fs :as fs]
    [babashka.process :as p]
    [background-items.core :as core]
    [cheshire.core :as json]
    [clojure.string :as str]))

;; --- Environment & tool paths ----------------------------------------------

(def ^:private shell-file *file*)

(defn env-config []
  {:launchctl (or (System/getenv "BI_LAUNCHCTL") "/bin/launchctl")
   :osascript (or (System/getenv "BI_OSASCRIPT") "/usr/bin/osascript")
   :sudo (or (System/getenv "BI_SUDO") "/usr/bin/sudo")
   :sfltool (System/getenv "BI_SFLTOOL")
   :scripts-dir (or (System/getenv "BI_SCRIPTS_DIR")
                    (str (fs/path (fs/parent (fs/parent (fs/parent shell-file))) "scripts")))
   :self-bin (or (System/getenv "BI_SELF_BIN") "background-items")
   :default-config (or (System/getenv "BACKGROUND_ITEMS_CONFIG")
                       "/etc/background-items/config.json")})

(defn warn! [msg]
  (binding [*out* *err*]
    (println (str "background-items: " msg))))

(defn emit-json! [data]
  (println (json/generate-string data {:pretty true})))

(defn run-cmd
  "Runs a subprocess without throwing on non-zero exit."
  [cmd & {:keys [in]}]
  (let [opts (cond-> {:out :string :err :string :continue true}
               in (assoc :in in))]
    (apply p/shell opts cmd)))

(defn current-uid []
  (let [{:keys [exit out]} (run-cmd ["id" "-u"])]
    (when (zero? exit)
      (parse-long (str/trim out)))))

(defn resolve-user-uid [config]
  (if-let [uid (:uid config)]
    uid
    (let [{:keys [exit out]} (run-cmd ["id" "-u" "--" (:user config)])]
      (if (zero? exit)
        (parse-long (str/trim out))
        (throw (ex-info (str "could not resolve uid for user " (:user config))
                        {:user (:user config)}))))))

(defn read-config [path]
  (json/parse-string (slurp path) true))

;; --- System observation ----------------------------------------------------

(defn launchd-loaded? [env target label]
  (zero? (:exit (run-cmd [(:launchctl env) "print" (str target "/" label)]))))

(defn launchd-disabled-labels [env target]
  (let [{:keys [out]} (run-cmd [(:launchctl env) "print-disabled" target])]
    (core/parse-disabled-labels out)))

(defn observe-items
  "Observes launchd and filesystem state for configured items."
  [env config uid & {:keys [only-state include-disabled?]}]
  (let [selected (filter (fn [{:keys [label state]}]
                           (and (not (str/blank? label))
                                (or (nil? only-state) (= state only-state))))
                         (:items config))
        targets (into #{}
                      (keep (fn [{:keys [domain]}]
                              (:ok (core/domain-target domain uid))))
                      selected)
        disabled-by-target (if include-disabled?
                             (into {}
                                   (map (fn [t] [t (launchd-disabled-labels env t)]))
                                   targets)
                             {})]
    (into {}
          (map (fn [{:keys [label domain plists extraPaths]}]
                 (let [{:keys [ok]} (core/domain-target domain uid)
                       loaded? (when ok (launchd-loaded? env ok label))
                       disabled? (when (and include-disabled? ok)
                                   (contains? (get disabled-by-target ok #{}) label))
                       existing-plists (vec (filter #(or (fs/regular-file? %)
                                                         (fs/sym-link? %))
                                                    (or plists [])))
                       existing-extra (vec (filter #(fs/exists? % {:nofollow-links true})
                                                   (or extraPaths [])))]
                   [label {:loaded? (boolean loaded?)
                           :disabled? (boolean disabled?)
                           :existing-plists existing-plists
                           :existing-extra-paths existing-extra}])))
          selected)))

(defn observe-dir-plist-labels [config]
  (let [dirs (mapcat val (:dirs config))]
    (->> dirs
         (filter fs/directory?)
         (mapcat (fn [d]
                   (->> (fs/glob d "*.plist")
                        (map (fn [f]
                               (let [fname (fs/file-name f)]
                                 (subs fname 0 (- (count fname) (count ".plist")))))))))
         set)))

(defn observe-btm [env]
  (let [sfltool (if (not (str/blank? (:sfltool env)))
                  (:sfltool env)
                  (when (= 0 (current-uid))
                    "/usr/bin/sfltool"))]
    (if sfltool
      (let [{:keys [out]} (run-cmd [sfltool "dumpbtm"])]
        {:included? true
         :identifiers (core/parse-btm-identifiers out)})
      {:included? false
       :identifiers #{}})))

;; --- Action execution ------------------------------------------------------

(defn execute-item-action!
  [env json? {:keys [op domain label plist path] :as action}]
  (case op
    :launchctl-enable
    (let [{:keys [exit]} (run-cmd [(:launchctl env) "enable" (str domain "/" label)])]
      (when-not (zero? exit)
        (warn! (str label ": launchctl enable failed")))
      (assoc action :ok? (zero? exit)))

    :launchctl-bootstrap
    (let [{:keys [exit]} (run-cmd [(:launchctl env) "bootstrap" domain plist])]
      (when-not (zero? exit)
        (warn! (str label ": launchctl bootstrap " domain " " plist " failed")))
      (assoc action :ok? (zero? exit)))

    :launchctl-disable
    (let [{:keys [exit]} (run-cmd [(:launchctl env) "disable" (str domain "/" label)])]
      (when-not (zero? exit)
        (warn! (str label ": launchctl disable failed")))
      (assoc action :ok? (zero? exit)))

    :launchctl-bootout
    (let [{:keys [exit]} (run-cmd [(:launchctl env) "bootout" (str domain "/" label)])]
      (when-not (zero? exit)
        (warn! (str label ": launchctl bootout failed")))
      (assoc action :ok? (zero? exit)))

    :remove-file
    (do
      (when-not json?
        (println (str "background-items: " label ": removing " path)))
      (try
        (fs/delete-if-exists path)
        (assoc action :ok? true)
        (catch Exception _
          (warn! (str label ": could not remove " path))
          (assoc action :ok? false))))

    :remove-tree
    (do
      (when-not json?
        (println (str "background-items: " label ": removing " path)))
      (try
        (fs/delete-tree path)
        (assoc action :ok? true)
        (catch Exception _
          (warn! (str label ": could not remove " path))
          (assoc action :ok? false))))))

;; --- Open at Login ---------------------------------------------------------

(defn- applescript [env filename]
  (slurp (str (fs/path (:scripts-dir env) filename))))

(defn read-login-items [env]
  (let [{:keys [exit out]} (run-cmd [(:osascript env)]
                                    :in (applescript env "login-items-list.applescript"))]
    (if (zero? exit)
      {:ok (core/parse-lines out)}
      {:error "could not read login items (System Events)"})))

(defn run-login-items!
  [env config {:keys [dry-run? json?]}]
  (let [state-file (:loginItemsState config)
        desired (vec (or (:openAtLogin config) []))
        prev-added (if (fs/regular-file? state-file)
                     (core/parse-lines (slurp state-file))
                     [])]
    (if (and (empty? desired) (empty? prev-added))
      (do
        (when json?
          (emit-json! {:command "login-items" :dryRun (boolean dry-run?) :actions [] :warnings []}))
        0)
      (let [{:keys [ok error]} (read-login-items env)]
        (if error
          (do
            (warn! error)
            (when json?
              (emit-json! {:command "login-items" :dryRun (boolean dry-run?) :actions [] :warnings [error]}))
            0)
          (let [existing-paths (filter fs/exists? desired)
                plan (core/plan-login-items {:desired desired
                                             :previous-added prev-added
                                             :current ok
                                             :existing-paths existing-paths})]
            (doseq [w (:warnings plan)]
              (warn! w))
            (if dry-run?
              (do
                (if json?
                  (emit-json! {:command "login-items"
                               :dryRun true
                               :actions (:actions plan)
                               :warnings (:warnings plan)})
                  (println (core/format-dry-run-text :login-items (:actions plan))))
                0)
              (let [results
                    (reduce
                      (fn [{:keys [added-ok remove-failed executed]} {:keys [op path] :as action}]
                        (case op
                          :login-item-add
                          (let [{:keys [exit]} (run-cmd [(:osascript env) "-" path]
                                                        :in (applescript env "login-item-add.applescript"))]
                            (if (zero? exit)
                              (do
                                (when-not json?
                                  (println (str "background-items: open at login: added " path)))
                                {:added-ok (conj added-ok path)
                                 :remove-failed remove-failed
                                 :executed (conj executed (assoc action :ok? true))})
                              (do
                                (warn! (str "open at login: could not add " path))
                                {:added-ok added-ok
                                 :remove-failed remove-failed
                                 :executed (conj executed (assoc action :ok? false))})))

                          :login-item-remove
                          (let [{:keys [exit]} (run-cmd [(:osascript env) "-" path]
                                                        :in (applescript env "login-item-remove.applescript"))]
                            (if (zero? exit)
                              (do
                                (when-not json?
                                  (println (str "background-items: open at login: removed " path)))
                                {:added-ok added-ok
                                 :remove-failed remove-failed
                                 :executed (conj executed (assoc action :ok? true))})
                              (do
                                (warn! (str "open at login: could not remove " path))
                                {:added-ok added-ok
                                 :remove-failed (conj remove-failed path)
                                 :executed (conj executed (assoc action :ok? false))})))))
                      {:added-ok #{} :remove-failed #{} :executed []}
                      (:actions plan))
                    kept (core/finalize-login-items-state
                           {:desired desired
                            :previous-added prev-added
                            :current ok
                            :added-ok (:added-ok results)
                            :remove-failed (:remove-failed results)})]
                (fs/create-dirs (fs/parent state-file))
                (spit state-file (if (seq kept)
                                   (str (str/join "\n" kept) "\n")
                                   ""))
                (when json?
                  (emit-json! {:command "login-items"
                               :dryRun false
                               :actions (:executed results)
                               :warnings (:warnings plan)
                               :tracked kept}))
                0))))))))

(defn run-login-items-as-user!
  [env config config-path uid]
  (let [user (:user config)
        state-file (:loginItemsState config)
        has-open? (boolean (seq (:openAtLogin config)))
        has-state? (fs/regular-file? state-file)]
    (when (or has-open? has-state?)
      (let [{:keys [exit]} (run-cmd [(:launchctl env) "print" (str "gui/" uid)])]
        (if-not (zero? exit)
          (warn! (str "open at login: " user " has no GUI session; skipping until the next activation"))
          (let [{:keys [exit]} (run-cmd [(:launchctl env) "asuser" (str uid)
                                         (:sudo env) (str "--user=" user) "--"
                                         (:self-bin env) "--config" config-path "login-items"])]
            (when-not (zero? exit)
              (warn! "open at login: update failed"))))))))

;; --- Launchers -------------------------------------------------------------

(defn run-install-launchers!
  [{:keys [dir source names dry-run? json?]}]
  (let [manifest-path (when-not (str/blank? dir)
                        (str dir "/.managed-by-background-items"))
        manifest-exists? (boolean (and manifest-path (fs/regular-file? manifest-path)))
        prev-manifest (if manifest-exists?
                        (core/parse-lines (slurp manifest-path))
                        [])
        plan (core/plan-launchers {:dir dir
                                   :source source
                                   :names names
                                   :previous-manifest prev-manifest
                                   :manifest-exists? manifest-exists?
                                   :dir-is-symlink? (boolean (and dir (fs/sym-link? dir)))})]
    (cond
      (:error plan)
      (do
        (warn! (:error plan))
        (when json?
          (emit-json! {:command "install-launchers" :error (:error plan)}))
        (:exit-code plan))

      (:noop? plan)
      (do
        (when json?
          (emit-json! {:command "install-launchers" :dryRun (boolean dry-run?) :actions []}))
        0)

      dry-run?
      (do
        (if json?
          (emit-json! {:command "install-launchers" :dryRun true :actions (:actions plan)})
          (println (core/format-dry-run-text :install-launchers (:actions plan))))
        0)

      :else
      (let [root? (= 0 (current-uid))]
        (doseq [{:keys [op dir source name path names]} (:actions plan)]
          (case op
            :ensure-dir
            (fs/create-dirs path)

            :install-launcher
            (let [tmp (str dir "/." name ".tmp")]
              (fs/copy source tmp {:replace-existing true})
              (fs/set-posix-file-permissions tmp "r-xr-xr-x")
              (when root?
                (run-cmd ["chown" "root:wheel" tmp]))
              (fs/move tmp path {:replace-existing true :atomic-move true}))

            :remove-launcher
            (do
              (when-not json?
                (println (str "background-items: removing launcher " path)))
              (fs/delete-if-exists path))

            :write-manifest
            (spit path (str (str/join "\n" names) "\n"))

            :remove-manifest
            (fs/delete-if-exists path)))
        (when json?
          (emit-json! {:command "install-launchers" :dryRun false :actions (:actions plan)}))
        0))))

;; --- Top-level command dispatch --------------------------------------------

(defn run-command!
  "Executes a parsed command map and returns an integer exit code."
  [env {:keys [command config dry-run? json? error exit-code] :as opts}]
  (cond
    (= command :help)
    (do
      (println core/usage-text)
      0)

    error
    (do
      (if (= error :usage)
        (binding [*out* *err*] (println core/usage-text))
        (warn! error))
      exit-code)

    (= command :install-launchers)
    (run-install-launchers! opts)

    :else
    (let [cfg (read-config config)
          uid (resolve-user-uid cfg)]
      (case command
        :check
        (let [observed-items (observe-items env cfg uid :include-disabled? true)
              dir-plists (observe-dir-plist-labels cfg)
              btm (observe-btm env)
              report (core/plan-check cfg uid {:items-observed observed-items
                                               :dir-plist-labels dir-plists
                                               :btm-identifiers (:identifiers btm)
                                               :btm-included? (:included? btm)})]
          (doseq [w (:warnings report)]
            (warn! w))
          (if json?
            (emit-json! {:command "check"
                         :drifted (:drifted? report)
                         :driftedItems (:drifted report)
                         :untracked (:untracked report)
                         :btmIncluded (:btm-included? report)
                         :warnings (:warnings report)})
            (println (core/format-check-text report)))
          (if (:drifted? report) 1 0))

        (:apply :cleanup)
        (let [only-state (when (= command :cleanup) "absent")
              observed-items (observe-items env cfg uid :only-state only-state :include-disabled? false)
              plan (core/plan-items cfg uid observed-items :only-state only-state)]
          (doseq [w (:warnings plan)]
            (warn! w))
          (if dry-run?
            (do
              (if json?
                (emit-json! {:command (name command)
                             :dryRun true
                             :actions (:actions plan)
                             :warnings (:warnings plan)})
                (println (core/format-dry-run-text command (:actions plan))))
              0)
            (let [executed (mapv #(execute-item-action! env json? %) (:actions plan))]
              (when (= command :apply)
                (run-login-items-as-user! env cfg config uid))
              (when json?
                (emit-json! {:command (name command)
                             :dryRun false
                             :actions executed
                             :warnings (:warnings plan)}))
              0)))

        :login-items
        (run-login-items! env cfg opts)))))
