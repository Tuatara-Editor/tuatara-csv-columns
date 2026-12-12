;;;; test/bench.lisp --- csv-columns' speed benchmarks on a large file, run by Tuatara's speed harness.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.
;;;;
;;;; Run with the package loaded and Tuatara's test system, by the speed
;;;; harness (speed-env.sh TREE REPOSITORY), which gives the SPEED-...
;;;; functions used here and names the read-only test data in
;;;; TUATARA_SPEED_DATA. One session on gigantic.csv, 160 x 50: frames at the
;;;; start and at the end; one record rearranged, alone, as the work on each
;;;; line does it; 10,000 lines and 250,000 lines of a selection rearranged
;;;; and undone; the whole file rearranged in the background, keys typed
;;;; meanwhile, then frames on the result and the undo; the processor at
;;;; rest. The buffer is made writable (the file is read only), but the
;;;; file is never written. Each figure is printed on a SPEED line beside its
;;;; budget, with OVER when it is past it.

(in-package #:tuatara.tests)

(defparameter *csv-columns-bench-file*
  (format nil "~a/gigantic.csv" (uiop:getenv "TUATARA_SPEED_DATA"))
  "The large file the benchmarks open, never written.")

(defparameter *csv-columns-bench-answer* "$1,$2,$4,$5\"cent\",\"hello\""
  "The columns asked for, the manual's example: a column left out, text joined
to a field and a column of text.")

(defparameter *csv-columns-bench-layouts*
  '("$2,$1,$5" "$1,$2,$4,$5\"cent\",\"hello\"" "$NF,$*" "$3\" \"$1")
  "The answers one record is rearranged by, alone: fields alone, the manual's
example, the last field and the whole record, and fields joined by a space.")

(defvar *csv-columns-bench-buffer* nil
  "The buffer of the large file.")

(defvar *csv-columns-bench-time* 0
  "When the phase being timed began, monotonic seconds.")

(defun csv-columns-bench-typed (text)
  "TEXT as the keys that type it, a space as SPC."
  (map 'list (lambda (c) (if (char= c #\Space) "SPC" (string c))) text))

(defun csv-columns-bench-settle (test &optional (seconds 900))
  "Take in the jobs that end until TEST, a function of none, is true; SECONDS at
most. True when it came true."
  (loop with until = (+ (tuatara.bench::monotonic-seconds) seconds)
        until (funcall test)
        while (< (tuatara.bench::monotonic-seconds) until)
        do (sleep 0.005) (tuatara.runtime:take-in-jobs))
  (tuatara.runtime:take-in-jobs)
  (funcall test))

(defun csv-columns-bench-idle-p ()
  "True when no job runs."
  (notany #'tuatara.runtime:job-running-p tuatara.runtime:*jobs*))

(defun csv-columns-bench-select (first last)
  "Select in the large file from the start of line FIRST to the end of line
LAST, lines from 0."
  (let ((buffer *csv-columns-bench-buffer*))
    (setf (tuatara.buffer:buffer-mark buffer) (tuatara.buffer:buffer-goto-line buffer first)
          (tuatara.buffer:buffer-point buffer)
          (tuatara.buffer:buffer-line-end buffer (tuatara.buffer:buffer-goto-line buffer last))
          (tuatara.buffer:buffer-mark-active-p buffer) t)))

(defun csv-columns-bench-lines ()
  "How many lines the large file has."
  (tuatara.buffer:buffer-line-count *csv-columns-bench-buffer*))

(defun csv-columns-bench-verdict (figure budget)
  "OVER when FIGURE is past BUDGET, else empty."
  (if (> figure budget) "  OVER" ""))

(defun csv-columns-bench-keys (label box ms-budget &key (p95-budget ms-budget) (kib-budget 64))
  "Print the keys timed in BOX under LABEL with their budgets: the slowest key
in MS-BUDGET, the 95th percentile in P95-BUDGET, KiB a key in KIB-BUDGET, and
no wait on the editor's thread."
  (destructuring-bind (&key count p95 max kib waits &allow-other-keys) (speed-summary (car box))
    (speed-report (format nil "csv-columns ~a" label) (car box))
    (format t "~&SPEED   budget: max ~d ms~a, p95 ~d ms~a, ~:d KiB~a, no wait~a~@[ (only ~d keys)~]~%"
            ms-budget (csv-columns-bench-verdict max ms-budget) p95-budget (csv-columns-bench-verdict p95 p95-budget)
            kib-budget (csv-columns-bench-verdict kib kib-budget) (if waits "  OVER" "") (and (< count 3) count))))

(defun csv-columns-bench-records (count)
  "The text of the large file's first COUNT records after its header, each a
string as the work on lines hands a line over."
  (let ((rope (tuatara.buffer:buffer-text *csv-columns-bench-buffer*)))
    (loop for line from 1 to count
          for start = (tuatara.buffer:buffer-goto-line *csv-columns-bench-buffer* line)
          collect (tuatara.text:rope-string rope :start start :end (tuatara.text:rope-line-end rope start)))))

(defun csv-columns-bench-one-record (records)
  "Print the nanoseconds and octets one record of RECORDS takes to rearrange
alone (REARRANGED-RECORD), for each of *CSV-COLUMNS-BENCH-LAYOUTS*: the least
of five rounds over all of them."
  (let ((delimiter (char-code #\,)) (n (length records)))
    (dolist (answer *csv-columns-bench-layouts*)
      (let ((layout (csv-columns::parse-layout answer)) (best nil) (octets 0))
        (multiple-value-bind (width last) (csv-columns::layout-width layout)
          (dotimes (round 5)
            (sb-ext:gc)
            (let ((t0 (tuatara.bench::monotonic-seconds)) (b0 (tuatara.bench::bytes-consed)))
              (dolist (record records)
                (csv-columns::rearranged-record record (length record) delimiter layout width last))
              (let ((ns (/ (* 1d9 (- (tuatara.bench::monotonic-seconds) t0)) n)))
                (when (or (null best) (< ns best))
                  (setf best ns octets (round (- (tuatara.bench::bytes-consed) b0) n)))))))
        (format t "~&SPEED csv-columns one record by ~a: ~,0f ns, ~:d octets made (~:d records)~%"
                answer best octets n)))))

(defun csv-columns-bench-steps ()
  "The steps of the session (RUN-KEYS), each phase printing its SPEED lines."
  (let ((start-frames (list nil)) (start-pages (list nil)) (end-frames (list nil)) (end-pages (list nil))
        (small (list nil)) (small-undo (list nil)) (large (list nil)) (large-undo (list nil))
        (whole (list nil)) (during (list nil)) (after-start (list nil)) (after-end (list nil))
        (whole-undo (list nil)) (done-at nil) (consed 0))
    (flet ((work (function) (list function :tick))
           (alternate (n a b) (loop for k below n collect (if (evenp k) a b)))
           (ask () (append (list "C-c" "r" "a") (csv-columns-bench-typed *csv-columns-bench-answer*))))
      (append
       ;; the file open and its lines counted
       (work (lambda ()
               (setf *csv-columns-bench-buffer* (tuatara.command:current-buffer)
                     *csv-columns-bench-time* (tuatara.bench::monotonic-seconds))
               (csv-columns-bench-settle (lambda () (tuatara.buffer:buffer-indexed-p *csv-columns-bench-buffer*)))
               (format t "~&SPEED csv-columns file ~a, ~:d lines, counted in ~,1f s~%" *csv-columns-bench-file*
                       (csv-columns-bench-lines) (/ (speed-ms *csv-columns-bench-time*) 1000))))
       ;; frames at the start and at the end, the package loaded
       (list "M-<" :tick)
       (speed-key-steps (alternate 40 "C-n" "C-p") start-frames)
       (speed-key-steps (alternate 20 "C-v" "M-v") start-pages)
       (list "M->" :tick)
       (speed-key-steps (alternate 40 "C-p" "C-n") end-frames)
       (speed-key-steps (alternate 20 "M-v" "C-v") end-pages)
       (work (lambda ()
               (csv-columns-bench-keys "frames, start (C-n C-p)" start-frames 8)
               (csv-columns-bench-keys "frames, start (C-v M-v)" start-pages 8 :kib-budget 200)
               (csv-columns-bench-keys "frames, end (C-p C-n)" end-frames 8)
               (csv-columns-bench-keys "frames, end (M-v C-v)" end-pages 8 :kib-budget 200)
               (csv-columns-bench-one-record (csv-columns-bench-records 100000))))
       ;; the file is read only on disk: the buffer made writable, the file never saved
       (list "M-<" :tick "C-x C-q" :tick)
       ;; 10,000 lines of a selection, done on the editor's thread, and undone
       (loop repeat 3
             append (work (lambda () (csv-columns-bench-select 1000 10999)))
             append (ask)
             append (speed-key-steps '("RET") small)
             append (work (lambda () (csv-columns-bench-settle #'csv-columns-bench-idle-p)))
             append (speed-key-steps '("C-x u") small-undo))
       ;; 250,000 lines, about 30 MB, still below where the work goes to the background
       (loop repeat 2
             append (work (lambda () (csv-columns-bench-select 1000 250999)))
             append (ask)
             append (speed-key-steps '("RET") large)
             append (work (lambda () (csv-columns-bench-settle #'csv-columns-bench-idle-p)))
             append (speed-key-steps '("C-x u") large-undo))
       (work (lambda ()
               (format t "~&SPEED csv-columns last said: ~a~%"
                       (tuatara.command:editor-message tuatara.command:*editor*))
               (csv-columns-bench-keys "10,000 lines rearranged" small 16 :kib-budget 100000)
               (csv-columns-bench-keys "10,000 lines undone" small-undo 16 :kib-budget 100000)
               (csv-columns-bench-keys "250,000 lines rearranged" large 16 :kib-budget 1000000)
               (csv-columns-bench-keys "250,000 lines undone" large-undo 16 :kib-budget 1000000)
               (setf (tuatara.buffer:buffer-mark-active-p *csv-columns-bench-buffer*) nil)
               (tuatara.bench::wait-for-others-quiet)))
       ;; the whole file in the background, keys typed meanwhile
       (ask)
       (work (lambda ()
               (setf consed (tuatara.bench::bytes-consed)
                     *csv-columns-bench-time* (tuatara.bench::monotonic-seconds))))
       (speed-key-steps '("RET") whole)
       (speed-key-steps (alternate 3000 "C-n" "C-p") during
                        :pause 0.03 :collect nil
                        :before (lambda ()
                                  (or (not (csv-columns-bench-idle-p))
                                      (progn (unless done-at (setf done-at (speed-ms *csv-columns-bench-time*)))
                                             nil))))
       (work (lambda ()
               (csv-columns-bench-settle #'csv-columns-bench-idle-p)
               (let ((ms (or done-at (speed-ms *csv-columns-bench-time*)))
                     (lines (csv-columns-bench-lines)))
                 (format t "~&SPEED csv-columns whole file rearranged: ~,1f s, ~,2f GB/s, ~:d octets made a line; ~
                            ~a~a~%"
                         (/ ms 1000) (/ (tuatara:buffer-size *csv-columns-bench-buffer*) ms 1d6)
                         (round (- (tuatara.bench::bytes-consed) consed) lines)
                         (tuatara.command:editor-message tuatara.command:*editor*)
                         (csv-columns-bench-verdict ms 60000)))
               (format t "~&SPEED   budget: 60 s (a replacement of 100 million edits)~%")
               (csv-columns-bench-keys "rearranging the whole file asked" whole 8 :kib-budget 1024)
               (csv-columns-bench-keys "keys while the whole file is rearranged" during 16 :p95-budget 8)))
       ;; frames on the rearranged file, then the whole change undone
       (list "M-<" :tick)
       (speed-key-steps (alternate 40 "C-n" "C-p") after-start)
       (list "M->" :tick)
       (speed-key-steps (alternate 40 "C-p" "C-n") after-end)
       (speed-key-steps '("C-x u") whole-undo)
       (work (lambda ()
               (csv-columns-bench-settle #'csv-columns-bench-idle-p)
               (csv-columns-bench-keys "frames rearranged, start (C-n C-p)" after-start 8)
               (csv-columns-bench-keys "frames rearranged, end (C-p C-n)" after-end 8)
               (csv-columns-bench-keys "whole file undone" whole-undo 16 :kib-budget 1024)))
       ;; the processor at rest
       (work (lambda ()
               (csv-columns-bench-settle #'csv-columns-bench-idle-p)
               (sleep 2)
               (multiple-value-bind (rows total) (speed-cpu-at-rest 10)
                 (format t "~&SPEED csv-columns at rest over 10 s: ~,2f % of a processor~a~%" total
                         (csv-columns-bench-verdict total 0))
                 (loop for (name tid percent) in rows repeat 8
                       do (format t "~&SPEED   ~a (~d) ~,2f %~%" name tid percent)))))))))

(let ((*print-right-margin* 100000))
  (run-keys (csv-columns-bench-steps) :file *csv-columns-bench-file* :width 160 :height 50 :keep-history nil))
