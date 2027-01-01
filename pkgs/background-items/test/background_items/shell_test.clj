(ns background-items.shell-test
  "End-to-end CLI tests running `background-items` against the launchctl,
   osascript, sudo, sfltool, and wait4path stubs in tests/stubs/background-items."
  (:require
    [babashka.fs :as fs]
    [babashka.process :as p]
    [cheshire.core :as json]
    [clojure.string :as str]
    [clojure.test :refer [deftest is testing]]))

(def repo-root
  (str (fs/canonicalize (fs/path (fs/parent (fs/parent (fs/parent (fs/parent (fs/parent *file*)))))))))

(def stubs-dir (str (fs/path repo-root "tests" "stubs" "background-items")))
(def fixtures-dir (str (fs/path repo-root "tests" "fixtures" "background-items")))
(def launcher-src (str (fs/path repo-root "pkgs" "background-items" "launcher.sh")))

(defn- make-harness []
  (let [tmp (str (fs/create-temp-dir {:prefix "bi-test-"}))
        stub-state (str (fs/path tmp "state"))
        stub-log (str (fs/path tmp "log"))
        root (str (fs/path tmp "root"))
        home (str (fs/path root "Users" "alice"))
        config (str (fs/path tmp "config.json"))]
    (doseq [d [stub-state
               (fs/path home "Library" "LaunchAgents")
               (fs/path root "Library" "LaunchAgents")
               (fs/path root "Library" "LaunchDaemons")]]
      (fs/create-dirs d))
    (spit stub-log "")
    {:tmp tmp
     :stub-state stub-state
     :stub-log stub-log
     :root root
     :home home
     :config config}))

(defn- gui-item [{:keys [root home]} label state & [extra]]
  {:label label
   :state state
   :domain "gui"
   :plists [(str home "/Library/LaunchAgents/" label ".plist")
            (str root "/Library/LaunchAgents/" label ".plist")]
   :extraPaths (vec (or extra []))})

(defn- system-item [{:keys [root]} label state & [extra]]
  {:label label
   :state state
   :domain "system"
   :plists [(str root "/Library/LaunchDaemons/" label ".plist")]
   :extraPaths (vec (or extra []))})

(defn- write-config! [{:keys [root home config]} items & [open-at-login]]
  (spit config
        (json/generate-string
          {:user "alice"
           :uid 501
           :home home
           :dirs {:gui [(str home "/Library/LaunchAgents")
                        (str root "/Library/LaunchAgents")]
                  :system [(str root "/Library/LaunchDaemons")]}
           :items (vec items)
           :openAtLogin (vec (or open-at-login []))
           :loginItemsState (str home "/Library/Application Support/background-items/open-at-login")})))

(defn- run-bi
  "Runs the built `BI_SCRIPT` binary (when set) or `bb -m background-items.cli`."
  [{:keys [stub-state stub-log config]} args & {:keys [extra-env omit-config?]}]
  (let [bi-script (System/getenv "BI_SCRIPT")
        base-cmd (if (not (str/blank? bi-script))
                   [bi-script]
                   ["bb" "--config" (str (fs/path repo-root "pkgs" "background-items" "bb.edn"))
                    "-m" "background-items.cli" "--"])
        full-cmd (into base-cmd
                       (if omit-config?
                         args
                         (into ["--config" config] args)))
        env (merge {"BI_LAUNCHCTL" (str (fs/path stubs-dir "launchctl"))
                    "BI_OSASCRIPT" (str (fs/path stubs-dir "osascript"))
                    "BI_SUDO" (str (fs/path stubs-dir "sudo"))
                    "BI_TEST_FIXTURES" fixtures-dir
                    "STUB_STATE" stub-state
                    "STUB_LOG" stub-log}
                   (when (not (str/blank? bi-script))
                     {"BI_SELF_BIN" bi-script})
                   extra-env)]
    (apply p/shell {:out :string :err :string :continue true :extra-env env} full-cmd)))

(defn- lines-of [path]
  (if (fs/regular-file? path)
    (->> (str/split-lines (slurp path))
         (remove str/blank?)
         vec)
    []))

(deftest absent-apply-and-dry-run-json
  (let [{:keys [tmp stub-state stub-log root home] :as h} (make-harness)]
    (try
      (spit (str home "/Library/LaunchAgents/com.google.keystone.agent.plist") "")
      (spit (str root "/Library/LaunchAgents/com.google.keystone.agent.plist") "")
      (spit (str root "/Library/LaunchDaemons/com.google.keystone.daemon.plist") "")
      (spit (str home "/Library/LaunchAgents/com.google.keystone.agent.plist.bak") "")
      (spit (str home "/Library/LaunchAgents/com.other.agent.plist") "")
      (fs/create-dirs (str home "/Library/Application Support/Google/GoogleUpdater/x"))
      (fs/create-dirs (str root "/Library/Google/Other"))
      (spit (str stub-state "/loaded")
            "gui/501/com.google.keystone.agent\nsystem/com.google.keystone.daemon\ngui/501/com.other.agent\n")
      (write-config! h [(gui-item h "com.google.keystone.agent" "absent"
                                  [(str home "/Library/Application Support/Google/GoogleUpdater")])
                        (system-item h "com.google.keystone.daemon" "absent")])

      (testing "--dry-run --json computes plan without mutating"
        (let [{:keys [exit out]} (run-bi h ["--dry-run" "--json" "apply"])
              parsed (json/parse-string out true)]
          (is (= 0 exit))
          (is (= "apply" (:command parsed)))
          (is (true? (:dryRun parsed)))
          (is (= 6 (count (:actions parsed))))
          (is (fs/exists? (str home "/Library/LaunchAgents/com.google.keystone.agent.plist")))
          (is (not (some #(str/includes? % "bootout") (lines-of stub-log))))))

      (testing "apply executes plan and leaves unlisted files and jobs untouched"
        (let [{:keys [exit]} (run-bi h ["apply"])]
          (is (= 0 exit))
          (is (not (fs/exists? (str home "/Library/LaunchAgents/com.google.keystone.agent.plist"))))
          (is (not (fs/exists? (str root "/Library/LaunchAgents/com.google.keystone.agent.plist"))))
          (is (not (fs/exists? (str root "/Library/LaunchDaemons/com.google.keystone.daemon.plist"))))
          (is (not (fs/exists? (str home "/Library/Application Support/Google/GoogleUpdater"))))
          (is (fs/exists? (str home "/Library/LaunchAgents/com.google.keystone.agent.plist.bak")))
          (is (fs/exists? (str home "/Library/LaunchAgents/com.other.agent.plist")))
          (is (fs/directory? (str root "/Library/Google/Other")))
          (is (some #{"gui/501/com.other.agent"} (lines-of (str stub-state "/loaded"))))
          (is (some #{"launchctl bootout gui/501/com.google.keystone.agent"} (lines-of stub-log)))
          (is (some #{"launchctl bootout system/com.google.keystone.daemon"} (lines-of stub-log)))))
      (finally
        (fs/delete-tree tmp)))))

(deftest absent-refuses-unsafe-extra-path
  (let [{:keys [tmp] :as h} (make-harness)]
    (try
      (write-config! h [(gui-item h "com.x" "absent" ["/" "/Library" "/a/../b"])])
      (let [{:keys [exit err]} (run-bi h ["apply"])]
        (is (= 0 exit))
        (is (= 3 (count (re-seq #"refusing to remove unsafe path" err)))))
      (finally
        (fs/delete-tree tmp)))))

(deftest cleanup-runs-only-absent-items
  (let [{:keys [tmp stub-state stub-log home] :as h} (make-harness)]
    (try
      (spit (str home "/Library/LaunchAgents/com.gone.plist") "")
      (spit (str home "/Library/LaunchAgents/com.off.plist") "")
      (spit (str stub-state "/loaded") "gui/501/com.off\n")
      (write-config! h [(gui-item h "com.gone" "absent")
                        (gui-item h "com.off" "off")])
      (let [{:keys [exit]} (run-bi h ["cleanup"])]
        (is (= 0 exit))
        (is (not (fs/exists? (str home "/Library/LaunchAgents/com.gone.plist"))))
        (is (some #{"gui/501/com.off"} (lines-of (str stub-state "/loaded"))))
        (is (not (some #(str/includes? % "disable") (lines-of stub-log)))))
      (finally
        (fs/delete-tree tmp)))))

(deftest off-and-on-lifecycle
  (let [{:keys [tmp stub-state stub-log root] :as h} (make-harness)]
    (try
      (spit (str root "/Library/LaunchDaemons/com.off.plist") "")
      (spit (str root "/Library/LaunchAgents/com.on.plist") "")
      (spit (str stub-state "/loaded") "system/com.off\n")
      (spit (str stub-state "/disabled") "gui/501/com.on\n")
      (write-config! h [(system-item h "com.off" "off")
                        (gui-item h "com.on" "on")
                        (gui-item h "com.on-missing" "on")])
      (let [{:keys [exit]} (run-bi h ["apply"])]
        (is (= 0 exit))
        (is (some #{"system/com.off"} (lines-of (str stub-state "/disabled"))))
        (is (not (some #{"system/com.off"} (lines-of (str stub-state "/loaded")))))
        (is (fs/exists? (str root "/Library/LaunchDaemons/com.off.plist")))
        (is (not (some #{"gui/501/com.on"} (lines-of (str stub-state "/disabled")))))
        (is (some #{(str "launchctl bootstrap gui/501 " root "/Library/LaunchAgents/com.on.plist")}
                  (lines-of stub-log)))
        (is (some #{"gui/501/com.on"} (lines-of (str stub-state "/loaded"))))
        (is (some #{"launchctl enable gui/501/com.on-missing"} (lines-of stub-log)))
        (is (not (some #(str/includes? % "bootstrap gui/501")
                       (filter #(str/includes? % "com.on-missing") (lines-of stub-log))))))
      (finally
        (fs/delete-tree tmp)))))

(deftest check-text-and-json-reports
  (let [{:keys [tmp stub-state stub-log root home] :as h} (make-harness)]
    (try
      (spit (str home "/Library/LaunchAgents/com.google.keystone.agent.plist") "")
      (spit (str root "/Library/LaunchDaemons/com.off.plist") "")
      (spit (str home "/Library/LaunchAgents/com.untracked.agent.plist") "")
      (spit (str stub-state "/loaded") "system/com.off\n")
      (write-config! h [(gui-item h "com.google.keystone.agent" "absent")
                        (system-item h "com.off" "off")])

      (testing "check reports drift in JSON and exits 1 without mutating"
        (let [{:keys [exit out]} (run-bi h ["--check" "--json"]
                                         :extra-env {"BI_SFLTOOL" (str (fs/path stubs-dir "sfltool"))})
              parsed (json/parse-string out true)]
          (is (= 1 exit))
          (is (true? (:drifted parsed)))
          (is (= 2 (count (:driftedItems parsed))))
          (is (not (some #(re-find #"launchctl (enable|disable|bootout|bootstrap)" %) (lines-of stub-log))))))

      (testing "after apply, check exits 0 and lists untracked items excluding listed ones"
        (is (= 0 (:exit (run-bi h ["apply"]))))
        (let [{:keys [exit out]} (run-bi h ["--check"]
                                         :extra-env {"BI_SFLTOOL" (str (fs/path stubs-dir "sfltool"))})
              untracked-part (second (str/split out #"Untracked"))]
          (is (= 0 exit))
          (is (str/includes? out "differs from the configuration:\n  (none)"))
          (is (str/includes? out "  com.untracked.agent"))
          (is (str/includes? out "  com.bjango.istatmenus"))
          (is (str/includes? out "  org.nixos.nix-gc"))
          (is (not (str/includes? untracked-part "com.google.keystone.agent")))
          (is (not (str/includes? untracked-part "com.off")))))
      (finally
        (fs/delete-tree tmp)))))

(deftest open-at-login-lifecycle
  (let [{:keys [tmp stub-state root home] :as h} (make-harness)]
    (try
      (fs/create-dirs (str root "/Applications/A.app"))
      (fs/create-dirs (str root "/Applications/B.app"))
      (spit (str stub-state "/login-items")
            (str "/Applications/Preexisting.app\n" root "/Applications/B.app\n"))
      (write-config! h [] [(str root "/Applications/A.app")
                           (str root "/Applications/B.app/")
                           (str root "/Applications/Missing.app")])
      (let [{:keys [exit err]} (run-bi h ["login-items"])
            state-file (str home "/Library/Application Support/background-items/open-at-login")]
        (is (= 0 exit))
        (is (some #{(str root "/Applications/A.app")} (lines-of (str stub-state "/login-items"))))
        (is (str/includes? err "Missing.app does not exist"))
        (is (= [(str root "/Applications/A.app")] (lines-of state-file)))

        (write-config! h [] [])
        (is (= 0 (:exit (run-bi h ["login-items"]))))
        (is (not (some #{(str root "/Applications/A.app")} (lines-of (str stub-state "/login-items")))))
        (is (some #{(str root "/Applications/B.app")} (lines-of (str stub-state "/login-items"))))
        (is (some #{"/Applications/Preexisting.app"} (lines-of (str stub-state "/login-items"))))
        (is (empty? (lines-of state-file))))
      (finally
        (fs/delete-tree tmp)))))

(deftest apply-delegates-login-items-only-when-gui-session-exists
  (let [{:keys [tmp stub-state stub-log root] :as h} (make-harness)]
    (try
      (fs/create-dirs (str root "/Applications/A.app"))
      (write-config! h [] [(str root "/Applications/A.app")])
      (let [{:keys [exit err]} (run-bi h ["apply"])]
        (is (= 0 exit))
        (is (str/includes? err "no GUI session"))
        (is (not (fs/exists? (str stub-state "/login-items")))))

      (when (not (str/blank? (System/getenv "BI_SCRIPT")))
        (spit (str stub-state "/gui-session") "")
        (let [{:keys [exit]} (run-bi h ["apply"])]
          (is (= 0 exit))
          (is (some #(re-find #"^launchctl asuser 501 .*/sudo --user=alice -- .* login-items$" %)
                    (lines-of stub-log)))
          (is (some #{(str root "/Applications/A.app")} (lines-of (str stub-state "/login-items"))))))
      (finally
        (fs/delete-tree tmp)))))

(deftest install-launchers-lifecycle
  (let [{:keys [tmp] :as h} (make-harness)
        dir (str (fs/path tmp "libexec" "nix-launchd"))]
    (try
      (let [{:keys [exit]} (run-bi h ["install-launchers" "--dir" dir "--source" launcher-src
                                      "--" "Nix GC" "Nix Darwin Activation"]
                                   :omit-config? true)]
        (is (= 0 exit))
        (is (fs/executable? (str dir "/Nix GC")))
        (is (not (fs/sym-link? (str dir "/Nix GC"))))
        (is (= (slurp launcher-src) (slurp (str dir "/Nix Darwin Activation"))))
        (spit (str dir "/someone-elses-file") ""))

      (is (= 0 (:exit (run-bi h ["install-launchers" "--dir" dir "--source" launcher-src
                                 "--" "Nix GC"]
                              :omit-config? true))))
      (is (fs/exists? (str dir "/Nix GC")))
      (is (not (fs/exists? (str dir "/Nix Darwin Activation"))))
      (is (fs/exists? (str dir "/someone-elses-file")))

      (is (= 0 (:exit (run-bi h ["install-launchers" "--dir" dir "--source" launcher-src "--"]
                              :omit-config? true))))
      (is (not (fs/exists? (str dir "/Nix GC"))))
      (is (not (fs/exists? (str dir "/.managed-by-background-items"))))
      (is (fs/exists? (str dir "/someone-elses-file")))

      (is (not= 0 (:exit (run-bi h ["install-launchers" "--dir" dir "--source" launcher-src "--" "a/b"]
                                 :omit-config? true))))

      (testing "refuses symlinked directory"
        (let [target (str (fs/path tmp "elsewhere"))
              link (str (fs/path tmp "link"))]
          (fs/create-dirs target)
          (fs/create-sym-link link target)
          (let [{:keys [exit err]} (run-bi h ["install-launchers" "--dir" link "--source" launcher-src
                                              "--" "Nix GC"]
                                           :omit-config? true)]
            (is (= 1 exit))
            (is (str/includes? err "is a symlink; not installing launchers"))
            (is (empty? (fs/list-dir target))))))
      (finally
        (fs/delete-tree tmp)))))

(deftest launcher-waits-for-store-and-execs-in-same-pid
  (let [{:keys [tmp stub-log]} (make-harness)
        launcher (str (fs/path tmp "launcher"))
        wait4path-stub (str (fs/path stubs-dir "wait4path"))]
    (try
      (spit launcher (str/replace (slurp launcher-src)
                                  #"(?m)^/bin/wait4path "
                                  (str wait4path-stub " ")))
      (let [proc (p/process ["/bin/sh" launcher "/bin/sh" "-c"
                             "echo \"command $$ [$0] [$1]\" >>\"$STUB_LOG\""
                             "a b" "c"]
                            {:out :string :err :string :extra-env {"STUB_LOG" stub-log}})
            pid (.pid (:proc proc))
            res @proc]
        (is (= 0 (:exit res)))
        (is (= (str "wait4path /nix/store\ncommand " pid " [a b] [c]\n")
               (slurp stub-log))))
      (finally
        (fs/delete-tree tmp)))))
