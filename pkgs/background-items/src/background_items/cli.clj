(ns background-items.cli
  "CLI entry point for `background-items`."
  (:require
    [background-items.core :as core]
    [background-items.shell :as shell]))

(defn -main [& args]
  (let [env (shell/env-config)
        parsed (core/parse-args args (:default-config env))
        code (shell/run-command! env parsed)]
    (System/exit code)))
