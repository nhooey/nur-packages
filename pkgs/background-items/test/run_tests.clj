(ns run-tests
  (:require
    [background-items.core-test]
    [background-items.shell-test]
    [clojure.test :as t]))

(defn -main [& _args]
  (let [{:keys [fail error]} (t/run-tests 'background-items.core-test
                                          'background-items.shell-test)]
    (System/exit (if (zero? (+ fail error)) 0 1))))
