;;;; test.lisp --- The csv-columns package: columns rearranged.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.

(in-package #:tuatara.tests)

(define-test csv-columns
  :description "The csv-columns package: columns rearranged, numbered as *column-number-start* says, on disk too.")

(defun csv-columns-keys (text)
  "TEXT as the keys that type it, a space as SPC."
  (format nil "~{~a~^ ~}" (map 'list (lambda (c) (if (char= c #\Space) "SPC" (string c))) text)))

(defun csv-columns-after (keys text &key on-disk (mode "csv-mode") crlf)
  "The text after typing KEYS on TEXT in MODE, with CRLF its lines ending
with a carriage return and a newline. With ON-DISK, the work goes to disk in
the background, in tiny pieces, a few lines each, so that a small text exercises
it."
  (flet ((run ()
           (session-text (nth-value 1 (run-keys-in-turns (list (format nil "M-x ~a RET ~a"
                                                                       (csv-columns-keys mode) keys)
                                                               "")
                                                         :text text :width 100 :crlf crlf)))))
    (if on-disk
        (let ((tuatara.defaults::*rewrite-threshold* 0)
              (tuatara.defaults::*rewrite-piece* 16)
              (tuatara.defaults::*rewrite-checkpoint* 8))
          (run))
        (run))))

(defparameter *csv-columns-sample*
  (concatenate 'string
               (format nil "NAME,CITY,NOTE~%Ann,Auckland,tea~%Bob,\"Napier, Hawke's Bay\",coffee~%")
               (format nil "Cat,Nelson,\"said \"\"hi\"\"\"~%Dan,Auckland~%"))
  "Records: a quoted field holding the separator, one holding doubled quotes, one short a field.")

(define-test (csv-columns layout-read)
  (is equal '((0) (1) (3) (4 "cent") ("hello")) (csv-columns::parse-layout "$1,$2,$4,$5\"cent\",\"hello\""))
  (is equal '((:last) (:record) (2 " " 0)) (csv-columns::parse-layout "$NF, $* , $3 \" \" $1"))
  (is equal '(("a\"b\\")) (csv-columns::parse-layout "\"a\\\"b\\\\\""))
  (is equal '((0) () (1)) (csv-columns::parse-layout "$1,,$2"))
  (fail (csv-columns::parse-layout "$x"))
  (fail (csv-columns::parse-layout "\"open"))
  (fail (csv-columns::parse-layout "$1 + $2"))
  ;; a typing slip is refused in words, and a digit of another script is no number
  (fail (csv-columns::parse-layout "$x") 'tuatara:refusal)
  (fail (csv-columns::parse-layout (format nil "$~c" (code-char #x661))) 'tuatara:refusal)
  ;; a column number past a fixnum's reach is refused as the layout's fault, not met as a type error later
  (is equal '((999999998)) (csv-columns::parse-layout "$999999999"))
  (true (search "so many columns" (handler-case (progn (csv-columns::parse-layout "$99999999999999999999") "")
                                    (error (e) (princ-to-string e))))))

;;; Columns number as *column-number-start* says; the layout keeps indexes from 0.

(defmacro with-column-start ((start &optional (dwim t)) &body body)
  "Run BODY with columns numbered from START and *LINE-COL-COUNT-DWIM* DWIM."
  `(let ((tuatara-user:*column-number-start* ,start)
         (tuatara-user:*line-col-count-dwim* ,dwim))
     ,@body))

(define-test (csv-columns column-numbers)
  (with-column-start (1)
    (is equal '((0) (1) (4)) (csv-columns::parse-layout "$1,$2,$5"))
    ;; an old $0 is the first column while dwim is true
    (is equal '((0) (0)) (csv-columns::parse-layout "$0,$1")))
  (with-column-start (0)
    (is equal '((0) (1) (4)) (csv-columns::parse-layout "$0,$1,$4"))
    (is equal '((:last) (:record)) (csv-columns::parse-layout "$NF,$*")))
  ;; an old $0 is refused, saying why, when dwim is nil
  (with-column-start (1 nil)
    (is equal '((1)) (csv-columns::parse-layout "$2"))
    (true (search "*column-number-start*" (handler-case (progn (csv-columns::parse-layout "$0") "")
                                            (tuatara:refusal (e) (princ-to-string e))))))
  ;; the question names the first column as the person counts it
  (dolist (start '(0 1))
    (with-column-start (start)
      (multiple-value-bind (f editor)
          (run-keys-in-turns (list "M-x c s v - m o d e RET C-c r a" "")
                             :text (format nil "a,b~%") :width 100)
        (declare (ignore editor))
        (true (tuatara.frontend.fake:fake-frame-showing
               f (format nil "Columns from $~d ($~:*~d,$~d,$~d" start (+ start 2) (1+ start))))))))

(define-test (csv-columns rearranged-by-start)
  (dolist (start '(0 1))
    (with-column-start (start)
      (flet ((spec (&rest numbers) (format nil "~{$~d~^,~}" (mapcar (lambda (n) (+ n start)) numbers))))
        (is string= (format nil "c,a~%")
            (csv-columns-after (format nil "C-c r a ~a RET" (csv-columns-keys (spec 2 0))) (format nil "a,b,c~%")))))))

(define-test (csv-columns record-rearranged)
  (flet ((arranged (spec record)
           (let ((new (csv-columns::rearranged-record record (length record) 44 (csv-columns::parse-layout spec))))
             (if (eq new t) record new))))
    ;; five columns: the third left out, cent joined to the fifth's value, hello added
    (is string= "a,b,d,ecent,hello" (arranged "$1,$2,$4,$5\"cent\",\"hello\"" "a,b,c,d,e"))
    ;; a field alone keeps its quotes as written; one joined is quoted anew when it needs it
    (is string= "\"x,y\",\"x,yZ\",\"q\"\"Z\"" (arranged "$2,$2\"Z\",$3\"Z\"" "a,\"x,y\",\"q\"\"\""))
    ;; a field the record lacks is empty; $NF the last; $* the record
    (is string= ",c,a,b,c" (arranged "$10,$NF,$*" "a,b,c"))
    ;; a quoted field joined to text is quoted again only when its value needs it
    (is string= "abcZ,\" xZ\"" (arranged "$1\"Z\",$2\"Z\"" "\"abc\",\" x\""))
    ;; $NF follows each record's own length
    (is string= "e" (arranged "$NF" "a,b,c,d,e"))
    (is string= "a" (arranged "$NF" "a"))
    ;; a byte-order mark stays at the start, no part of the first field
    (is string= (format nil "~cb,a" (code-char #xfeff)) (arranged "$2,$1" (format nil "~ca,b" (code-char #xfeff))))
    ;; a field far past the first ones is still found
    (is string= ",c" (arranged "$100000000,$3" "a,b,c"))))

(define-test (csv-columns rearranged)
  (dolist (on-disk '(nil t))
    ;; every line, the header too
    (is string= (concatenate 'string
                             (format nil "NOTE,NAME,NOTE!~%tea,Ann,tea!~%coffee,Bob,coffee!~%")
                             (format nil "\"said \"\"hi\"\"\",Cat,\"said \"\"hi\"\"!\"~%,Dan,!~%"))
        (csv-columns-after (format nil "C-c r a ~a RET" (csv-columns-keys "$3,$1,$3\"!\""))
                           *csv-columns-sample* :on-disk on-disk)))
  ;; a CRLF file keeps its line ends
  (is string= (format nil "b,a~a~%d,c~a~%" #\Return #\Return)
      (csv-columns-after "C-c r a $ 2 , $ 1 RET" (format nil "a,b~a~%c,d~a~%" #\Return #\Return) :crlf t)))

(define-test (csv-columns layout-of-blanks-asks-for-nothing)
  ;; spaces and tabs alone ask for no column; a comma after nothing is an empty one
  (dolist (blanks (list "" " " (string #\Tab) (format nil " ~c " #\Tab)))
    (is eq nil (csv-columns::parse-layout blanks)))
  (is equal '(nil nil) (csv-columns::parse-layout ","))
  (is string= *csv-columns-sample* (csv-columns-after "C-c r a RET" *csv-columns-sample*)))

(define-test (csv-columns records-read-no-further-than-needed)
  ;; a record is read to the last field the columns name, all of it for $NF or $*
  (is equal '(3 2) (multiple-value-list (csv-columns::layout-width (csv-columns::parse-layout "$3,$1"))))
  (is equal '(1 nil) (multiple-value-list (csv-columns::layout-width (csv-columns::parse-layout "$NF"))))
  (is equal '(2 nil) (multiple-value-list (csv-columns::layout-width (csv-columns::parse-layout "$2,$*\"x\""))))
  ;; what follows the last field named is never looked at, a quote left open there too
  (is string= "b,a" (csv-columns::rearranged-record "a,b,\"c" 5 44 (csv-columns::parse-layout "$2,$1"))))

(define-test (csv-columns whole-record-joined)
  ;; $* joined to text is one column of the record as written, its quotes doubled
  (is string= "\"\"\"a\"\",\"\"b\"\"x\""
      (csv-columns::rearranged-record "\"a\",\"b\"" 7 44 (csv-columns::parse-layout "$*\"x\"")))
  (is string= "\"a,b!\"" (csv-columns::rearranged-record "a,b" 3 44 (csv-columns::parse-layout "$*\"!\""))))

(define-test (csv-columns unchanged-records-kept)
  ;; a record that comes out as it was is kept, not rewritten or counted
  (is eq t (csv-columns::rearranged-record "a,b,c" 5 44 (csv-columns::parse-layout "$1,$2,$3")))
  (is eq t (csv-columns::rearranged-record "a,\"b,c\"" 7 44 (csv-columns::parse-layout "$*")))
  (is string= "b,a" (csv-columns::rearranged-record "a,b" 3 44 (csv-columns::parse-layout "$2,$1")))
  (multiple-value-bind (f editor)
      (run-keys-in-turns (list (format nil "M-x c s v - m o d e RET C-c r a ~a RET" (csv-columns-keys "$1,$2")) "")
                         :text (format nil "a,b~%c,d~%") :width 100)
    (true (tuatara.frontend.fake:fake-frame-showing f "Rearranged 0 records"))
    (is string= (format nil "a,b~%c,d~%") (session-text editor))))

(define-test (csv-columns quotes-worked-out-once)
  ;; whether a joined column needs quotes is worked out once for each record
  (let ((asked 0) (kept (fdefinition 'csv-columns::column-needs-quotes-p)))
    (setf (fdefinition 'csv-columns::column-needs-quotes-p)
          (lambda (&rest arguments) (incf asked) (apply kept arguments)))
    (unwind-protect
         (is string= "ab!" (csv-columns::rearranged-record "a,b" 3 44 (csv-columns::parse-layout "$1$2\"!\"")))
      (setf (fdefinition 'csv-columns::column-needs-quotes-p) kept))
    (is = 1 asked)))

;;; Records over several lines

(defun csv-columns-written (value quoted)
  "VALUE as a field of a record, in quotes when QUOTED is true or it needs them, each quote inside doubled."
  (if (or quoted
          (find-if (lambda (c) (find c (list #\, #\" #\Newline #\Return))) value)
          (and (plusp (length value))
               (or (char= (char value 0) #\Space) (char= (char value (1- (length value))) #\Space))))
      (with-output-to-string (o)
        (write-char #\" o)
        (loop for c across value do (when (char= c #\") (write-char c o)) (write-char c o))
        (write-char #\" o))
      value))

(defun csv-columns-read-back (text)
  "The records of TEXT, a list of the values of each, read a character at a time by the rules of RFC 4180."
  (let ((records '()) (record '()) (value '()) (i 0) (n (length text)))
    (flet ((field () (push (coerce (reverse value) 'string) record) (setf value '())))
      (loop while (< i n)
            do (if (char= (char text i) #\")
                   (loop (incf i)
                         (cond ((char/= (char text i) #\") (push (char text i) value))
                               ((and (< (1+ i) n) (char= (char text (1+ i)) #\")) (push #\" value) (incf i))
                               (t (incf i) (return))))
                   (loop until (find (char text i) (list #\, #\Newline #\Return))
                         do (push (char text i) value) (incf i)))
               (field)
               (unless (char= (char text i) #\,)
                 (when (char= (char text i) #\Return) (incf i))
                 (push (reverse record) records)
                 (setf record '()))
               (incf i)))
    (reverse records)))

(define-test (csv-columns records-over-lines-rearranged-whole)
  ;; the records of a list of fields, rearranged at once and in the background, are those of the fields rearranged
  (let* ((state 17) (both (format nil "~c~%" #\Return))
         (values (list "" "a" "bc" "x,y" "say \"hi\"" (format nil "one~%two") (format nil "one~atwo~a" both both)
                       (format nil "\",~%\",\"~%") " b " (format nil "~%"))))
    (flet ((pick (n) (setf state (mod (+ (* state 1103515245) 12345) 2147483648)) (mod (ash state -8) n)))
      (dotimes (round 60)
        (let* ((crlf (zerop (pick 2))) (line-end (if crlf both (string #\Newline)))
               (records (cons '("n" "v" "w" "x")
                              (loop repeat (1+ (pick 12)) collect (loop repeat 4 collect (elt values (pick 10))))))
               (text (format nil "~{~a~}"
                             (loop for record in records
                                   collect (format nil "~{~a~^,~}~a"
                                                   (mapcar (lambda (value) (csv-columns-written value (zerop (pick 3))))
                                                           record)
                                                   line-end)))))
          (is equal records (csv-columns-read-back text))
          (dolist (on-disk '(nil t))
            (let ((after (csv-columns-after (format nil "C-c r a ~a RET" (csv-columns-keys "$3,$1,$4\"!\",$2"))
                                            text :on-disk on-disk :crlf crlf)))
              (is equal (loop for (n v w x) in records collect (list w n (concatenate 'string x "!") v))
                  (csv-columns-read-back after) "round ~d, on disk ~a: ~s of ~s" round on-disk after text)
              ;; the line ends of the records too are what they were
              (is = (if crlf (length records) 0)
                  (- (count #\Return after)
                     (loop for record in records
                           sum (loop for value in record sum (count #\Return value))))))))))))

(define-test (csv-columns quoted-field-left-open)
  ;; from a record whose quoted field is never closed on nothing is changed, and its line is said
  (let ((text (format nil "n,v~%a,\"1~%2\"~%b,\"3~%c,4~%d,5~%")))
    (dolist (threshold (list tuatara.defaults::*rewrite-threshold* 0))
      (let ((tuatara.defaults::*rewrite-threshold* threshold))
        (multiple-value-bind (f editor)
            (run-keys-in-turns (list (format nil "M-x c s v - m o d e RET C-c r a ~a RET" (csv-columns-keys "$2,$1"))
                                     "")
                               :text text :width 120)
          (is string= (format nil "v,n~%\"1~%2\",a~%b,\"3~%c,4~%d,5~%") (session-text editor))
          (true (tuatara.frontend.fake:fake-frame-showing
                 f "From line 4 on nothing changed, a quoted field is open there. Rearranged 2 records")))))))

(define-test (csv-columns record-partly-selected-rearranged-whole)
  ;; one line of a record selected stands for the record, and the change is one step to undo
  (let ((text (format nil "n,v~%a,\"1~%2~%3\"~%b,4~%")))
    (dolist (threshold (list tuatara.defaults::*rewrite-threshold* 0))
      (dolist (undo '(nil t))
        (let ((tuatara.defaults::*rewrite-threshold* threshold) (at (search "2" text)))
          (is string= (if undo text (format nil "n,v~%\"1~%2~%3\",a~%b,4~%"))
              (session-text (nth-value 1 (run-keys-in-turns
                                          (list (format nil "C-c r a ~a RET" (csv-columns-keys "$2,$1"))
                                                (if undo "C-x u" "")
                                                "")
                                          :text text :mode 'tuatara.defaults::csv-mode :mark at :point (1+ at))))))))))

(defparameter *csv-columns-test-root* (make-pathname :name nil :type nil :defaults *load-truename*)
  "The package's directory, where its source and README are.")

(define-test (csv-columns csv-columns-readme-names-the-needed-tuatara)
  :description "The README names the Tuatara version that the Needs line of the source header names."
  (let* ((source (alexandria:read-file-into-string (merge-pathnames "csv-columns.lisp" *csv-columns-test-root*)))
         (readme (alexandria:read-file-into-string (merge-pathnames "README.md" *csv-columns-test-root*)))
         (needs (cl-ppcre:register-groups-bind (version) ("(?m)^;;;; Needs: Tuatara (\\S+)$" source) version))
         (named (cl-ppcre:register-groups-bind (version) ("(?m)^- Tuatara (\\S+) or later\\.$" readme) version)))
    (true needs)
    (is equal needs named)))

(define-test (csv-columns empty-record-still-a-record)
  ;; a record left with one empty column is an empty quoted field: readers of CSV pass over an empty line, and see no
  ;; record after the last line end; a line empty from the start stays as it is
  (loop for (text layout after) in '(("a,b~%,c~%x,y~%" "$1" "a~%\"\"~%x~%")
                                     ("a,b~%x,y~%,c" "$1" "a~%x~%\"\"")
                                     ("a,b~%x~%~%" "$2" "b~%\"\"~%~%")
                                     ("a,b~%x,~%" "$2,$3" "b,~%,~%")
                                     ("a,b~%\"\",c~%" "$1\"\"" "a~%\"\"~%"))
        do (dolist (on-disk '(nil t))
             (is string= (format nil after)
                 (csv-columns-after (format nil "C-c r a ~a RET" (csv-columns-keys layout)) (format nil text)
                                    :on-disk on-disk)
                 "~a of ~s, on disk ~a" layout text on-disk))))
