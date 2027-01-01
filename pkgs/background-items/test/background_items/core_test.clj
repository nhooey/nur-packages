(ns background-items.core-test
  (:require
    [background-items.core :as core]
    [clojure.string :as str]
    [clojure.test :refer [deftest is testing]]))

(deftest safe-path-validation
  (testing "accepts absolute paths at least two levels deep without traversal"
    (is (core/safe-path? "/Library/Google/GoogleSoftwareUpdate"))
    (is (core/safe-path? "/Users/alice/Library/Application Support/Google/GoogleUpdater"))
    (is (core/safe-path? "/a/b")))
  (testing "rejects root, top-level, relative, empty-component, and traversal paths"
    (is (not (core/safe-path? "/")))
    (is (not (core/safe-path? "/Library")))
    (is (not (core/safe-path? "/a/../b")))
    (is (not (core/safe-path? "/a/./b")))
    (is (not (core/safe-path? "/a//b")))
    (is (not (core/safe-path? "/a/b/")))
    (is (not (core/safe-path? "relative/path")))
    (is (not (core/safe-path? "")))))

(deftest valid-launcher-name-validation
  (is (core/valid-launcher-name? "Nix GC"))
  (is (core/valid-launcher-name? "Nix Darwin Activation"))
  (is (not (core/valid-launcher-name? "")))
  (is (not (core/valid-launcher-name? ".")))
  (is (not (core/valid-launcher-name? "..")))
  (is (not (core/valid-launcher-name? ".hidden")))
  (is (not (core/valid-launcher-name? "a/b")))
  (is (not (core/valid-launcher-name? "a\nb"))))

(deftest parse-disabled-labels-test
  (let [sample (str/join "\n"
                         ["\tdisabled services = {"
                          "\t\t\"com.example.off1\" => disabled"
                          "\t\t\"com.example.off2\" => true"
                          "\t\t\"com.example.on\" => enabled"
                          "\t\t\"com.example.on2\" => false"
                          "\t}"])]
    (is (= #{"com.example.off1" "com.example.off2"}
           (core/parse-disabled-labels sample))))
  (is (= #{} (core/parse-disabled-labels ""))))

(deftest parse-btm-identifiers-test
  (let [sample (str/join "\n"
                         ["  Identifier: 2.com.bjango.istatmenus"
                          "  Identifier: org.nixos.nix-gc"
                          "  Identifier: Unknown"
                          "  Identifier: 1.Unknown-helper"
                          "  Other: ignored"])]
    (is (= #{"com.bjango.istatmenus" "org.nixos.nix-gc"}
           (core/parse-btm-identifiers sample)))))

(deftest diff-item-state-transitions
  (testing "on: disabled and unloaded with existing plist"
    (let [item {:label "com.on"
                :state "on"
                :domain "gui"
                :plists ["/Library/LaunchAgents/com.on.plist"]
                :extraPaths []}
          res (core/diff-item item "gui/501" {:loaded? false
                                              :disabled? true
                                              :existing-plists ["/Library/LaunchAgents/com.on.plist"]
                                              :existing-extra-paths []})]
      (is (= ["disabled" "not loaded"] (:problems res)))
      (is (= [{:op :launchctl-enable :domain "gui/501" :label "com.on"}
              {:op :launchctl-bootstrap :domain "gui/501" :label "com.on" :plist "/Library/LaunchAgents/com.on.plist"}]
             (:actions res)))))

  (testing "on: already enabled and loaded has zero drift"
    (let [item {:label "com.on"
                :state "on"
                :domain "gui"
                :plists ["/Library/LaunchAgents/com.on.plist"]
                :extraPaths []}
          res (core/diff-item item "gui/501" {:loaded? true
                                              :disabled? false
                                              :existing-plists ["/Library/LaunchAgents/com.on.plist"]
                                              :existing-extra-paths []})]
      (is (= [] (:problems res)))
      (is (= [{:op :launchctl-enable :domain "gui/501" :label "com.on"}]
             (:actions res)))))

  (testing "off: enabled and loaded produces disable + bootout"
    (let [item {:label "com.off"
                :state "off"
                :domain "system"
                :plists ["/Library/LaunchDaemons/com.off.plist"]
                :extraPaths []}
          res (core/diff-item item "system" {:loaded? true
                                             :disabled? false
                                             :existing-plists ["/Library/LaunchDaemons/com.off.plist"]
                                             :existing-extra-paths []})]
      (is (= ["not disabled" "loaded"] (:problems res)))
      (is (= [{:op :launchctl-disable :domain "system" :label "com.off"}
              {:op :launchctl-bootout :domain "system" :label "com.off"}]
             (:actions res)))))

  (testing "absent: boots out, removes plists and safe extra paths, refuses unsafe extra paths"
    (let [item {:label "com.gone"
                :state "absent"
                :domain "gui"
                :plists ["/Users/alice/Library/LaunchAgents/com.gone.plist"]
                :extraPaths ["/Library/Gone/Data" "/" "/a/../b"]}
          res (core/diff-item item "gui/501" {:loaded? true
                                              :disabled? false
                                              :existing-plists ["/Users/alice/Library/LaunchAgents/com.gone.plist"]
                                              :existing-extra-paths ["/Library/Gone/Data"]})]
      (is (= ["loaded"
              "/Users/alice/Library/LaunchAgents/com.gone.plist exists"
              "/Library/Gone/Data exists"]
             (:problems res)))
      (is (= [{:op :launchctl-bootout :domain "gui/501" :label "com.gone"}
              {:op :remove-file :label "com.gone" :path "/Users/alice/Library/LaunchAgents/com.gone.plist"}
              {:op :remove-tree :label "com.gone" :path "/Library/Gone/Data"}]
             (:actions res)))
      (is (= 2 (count (:warnings res)))))))

(deftest plan-items-and-cleanup-filter
  (let [cfg {:items [{:label "com.gone" :state "absent" :domain "gui" :plists ["/p/a.plist"] :extraPaths []}
                     {:label "com.off" :state "off" :domain "gui" :plists ["/p/b.plist"] :extraPaths []}]}
        obs {"com.gone" {:loaded? false :disabled? false :existing-plists ["/p/a.plist"] :existing-extra-paths []}
             "com.off" {:loaded? true :disabled? false :existing-plists ["/p/b.plist"] :existing-extra-paths []}}
        cleanup-plan (core/plan-items cfg 501 obs :only-state "absent")]
    (is (= 1 (count (:items cleanup-plan))))
    (is (= [{:op :remove-file :label "com.gone" :path "/p/a.plist"}]
           (:actions cleanup-plan)))))

(deftest plan-check-and-formatting
  (let [cfg {:items [{:label "com.gone" :state "absent" :domain "gui" :plists ["/a.plist"] :extraPaths []}
                     {:label "com.off" :state "off" :domain "system" :plists [] :extraPaths []}]}
        obs {"com.gone" {:loaded? false :disabled? false :existing-plists ["/a.plist"] :existing-extra-paths []}
             "com.off" {:loaded? false :disabled? true :existing-plists [] :existing-extra-paths []}}
        report (core/plan-check cfg 501 {:items-observed obs
                                         :dir-plist-labels #{"com.gone" "com.untracked"}
                                         :btm-identifiers #{"com.off" "org.nixos.nix-gc"}
                                         :btm-included? false})
        text (core/format-check-text report)]
    (is (:drifted? report))
    (is (= ["com.untracked" "org.nixos.nix-gc"] (:untracked report)))
    (is (str/includes? text "com.gone (gui, want absent): /a.plist exists"))
    (is (str/includes? text "run with sudo"))))

(deftest plan-login-items-and-state-finalization
  (testing "adds missing desired apps, skips nonexistent, preserves preexisting non-managed"
    (let [plan (core/plan-login-items
                 {:desired ["/Applications/A.app" "/Applications/B.app/" "/Applications/Missing.app"]
                  :previous-added []
                  :current ["/Applications/Preexisting.app" "/Applications/B.app"]
                  :existing-paths ["/Applications/A.app" "/Applications/B.app/"]})]
      (is (not (:noop? plan)))
      (is (= [{:op :login-item-add :path "/Applications/A.app"}] (:actions plan)))
      (is (= ["open at login: /Applications/Missing.app does not exist; skipping"] (:warnings plan)))
      (is (= ["/Applications/A.app"]
             (core/finalize-login-items-state
               {:desired ["/Applications/A.app" "/Applications/B.app/"]
                :previous-added []
                :current ["/Applications/Preexisting.app" "/Applications/B.app"]
                :added-ok #{"/Applications/A.app"}
                :remove-failed #{}})))))

  (testing "removes only previously managed items dropped from desired; keeps failed removals"
    (let [plan (core/plan-login-items
                 {:desired []
                  :previous-added ["/Applications/A.app" "/Applications/Fail.app"]
                  :current ["/Applications/A.app" "/Applications/Fail.app" "/Applications/Preexisting.app"]
                  :existing-paths []})]
      (is (= [{:op :login-item-remove :path "/Applications/A.app"}
              {:op :login-item-remove :path "/Applications/Fail.app"}]
             (:actions plan)))
      (is (= ["/Applications/Fail.app"]
             (core/finalize-login-items-state
               {:desired []
                :previous-added ["/Applications/A.app" "/Applications/Fail.app"]
                :current ["/Applications/A.app" "/Applications/Fail.app" "/Applications/Preexisting.app"]
                :added-ok #{}
                :remove-failed #{"/Applications/Fail.app"}}))))))

(deftest plan-launchers-test
  (testing "rejects symlinked dir and invalid names"
    (is (= 1 (:exit-code (core/plan-launchers {:dir "/tmp/link" :source "/src" :names ["A"] :dir-is-symlink? true}))))
    (is (= 1 (:exit-code (core/plan-launchers {:dir "/tmp/d" :source "/src" :names ["a/b"] :dir-is-symlink? false})))))

  (testing "installs new names, removes obsolete valid manifest entries, ignores unsafe manifest entries"
    (let [plan (core/plan-launchers {:dir "/d"
                                     :source "/src"
                                     :names ["Nix GC"]
                                     :previous-manifest ["../escape" ".hidden" "Old Launcher" "Nix GC"]
                                     :manifest-exists? true
                                     :dir-is-symlink? false})]
      (is (= [{:op :ensure-dir :path "/d"}
              {:op :install-launcher :dir "/d" :source "/src" :name "Nix GC" :path "/d/Nix GC"}
              {:op :remove-launcher :dir "/d" :name "Old Launcher" :path "/d/Old Launcher"}
              {:op :write-manifest :path "/d/.managed-by-background-items" :names ["Nix GC"]}]
             (:actions plan))))))

(deftest parse-args-test
  (is (= {:config "/c.json" :dry-run? true :json? true :command :apply}
         (core/parse-args ["--config" "/c.json" "--dry-run" "--json" "apply"] "/default")))
  (is (= {:config "/default" :dry-run? false :json? true :command :check}
         (core/parse-args ["--check" "--json"] "/default")))
  (is (= {:config "/default"
          :dry-run? true
          :json? false
          :command :install-launchers
          :dir "/d"
          :source "/s"
          :names ["Nix GC" "Demo"]}
         (core/parse-args ["install-launchers" "--dir" "/d" "--source" "/s" "--dry-run" "--" "Nix GC" "Demo"]
                          "/default"))))
