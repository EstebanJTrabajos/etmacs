;;; et-org-improvements.el --- Generated from config.org -*- lexical-binding: t; -*-
(require 'org)
(require 'ob-core)
(require 'seq)

(defvar-local et/org-improvements--language-capf nil
  "Active language completion function for a new source block.")
(defvar-local et/org-improvements--language-body nil
  "Marker at the blank body line of a new source block.")
(defvar-local et/org-improvements--saved-corfu-on-exact-match nil
  "Previous buffer-local `corfu-on-exact-match' value.")
(defvar-local et/org-improvements--saved-corfu-on-exact-match-p nil
  "Non-nil when `corfu-on-exact-match' was saved.")

(defun et/org-improvements-babel-languages ()
  "Return configured Babel languages whose executor is available."
  (let (languages)
    (dolist (entry org-babel-load-languages)
      (let ((language (car entry)))
        (when (and (cdr entry)
                   (fboundp
                    (intern (format "org-babel-execute:%s" language))))
          (push (symbol-name language) languages))))
    (sort (delete-dups languages) #'string<)))

(defun et/org-improvements--language-table ()
  "Return a dynamic completion table for Org source-block languages.
The current input is offered as a candidate even when no Babel package is
loaded, so an unsupported language can still be entered before moving to
the block body."
  (lambda (string predicate action)
    (if (eq action 'metadata)
        '(metadata (category . et-org-source-language))
      (let ((candidates (et/org-improvements-babel-languages)))
        (when (and (not (string-empty-p string))
                   (not (member string candidates)))
          (setq candidates (cons string candidates)))
        (complete-with-action action candidates string predicate)))))

(defun et/org-improvements--cleanup-language-selection ()
  "Remove temporary language-selection state from the current buffer."
  (when et/org-improvements--language-capf
    (remove-hook 'completion-at-point-functions
                 et/org-improvements--language-capf t)
    (setq et/org-improvements--language-capf nil))
  (remove-hook 'completion-in-region-mode-hook
               #'et/org-improvements--completion-ended t)
  (when et/org-improvements--saved-corfu-on-exact-match-p
    (setq-local corfu-on-exact-match
                et/org-improvements--saved-corfu-on-exact-match)
    (setq et/org-improvements--saved-corfu-on-exact-match-p nil))
  (when (markerp et/org-improvements--language-body)
    (set-marker et/org-improvements--language-body nil))
  (setq et/org-improvements--language-body nil))

(defun et/org-improvements--finish-language (body)
  "Finish language entry for BODY, a marker at the empty block body."
  (let ((position (and (markerp body) (marker-position body))))
    (et/org-improvements--cleanup-language-selection)
    (when position
      (goto-char position))))

(defun et/org-improvements--completion-ended ()
  "Move to the body when completion ends without an explicit selection."
  (when (and et/org-improvements--language-capf
             (not (bound-and-true-p completion-in-region-mode)))
    (et/org-improvements--finish-language
     et/org-improvements--language-body)))

(defun et/org-improvements-select-language (language-start body)
  "Open completion after LANGUAGE-START for the block body at BODY.
BODY is a marker.  Completion uses the normal in-buffer UI.  When it
finishes, supported or unsupported language text is left in the header
and point moves to BODY."
  (setq et/org-improvements--language-body body)
  (let ((capf
         (lambda ()
           (when (and (marker-position body)
                      (>= (point) language-start)
                      (<= (point) (marker-position body)))
             (list language-start (point)
                   (et/org-improvements--language-table)
                   :exclusive 'no
                   :exit-function
                   (lambda (language _status)
                     (when (and language (not (string-empty-p language)))
                       (et/org-improvements--finish-language body))))))))
    (setq et/org-improvements--language-capf capf)
    (add-hook 'completion-at-point-functions capf nil t)
    (add-hook 'completion-in-region-mode-hook
              #'et/org-improvements--completion-ended nil t)
    (when (boundp 'corfu-on-exact-match)
      (setq et/org-improvements--saved-corfu-on-exact-match
            corfu-on-exact-match
            et/org-improvements--saved-corfu-on-exact-match-p t)
      (setq-local corfu-on-exact-match 'show))
    (condition-case nil
        (completion-at-point)
      (quit (et/org-improvements--finish-language body))
      (error (et/org-improvements--finish-language body)))))

(defun et/org-improvements--template-start ()
  "Return the start of a pending <s or <src template at point, or nil."
  (cond
   ((and (>= (point) 4)
         (string= (buffer-substring-no-properties (- (point) 4) (point))
                  "<src"))
    (- (point) 4))
   ((and (>= (point) 2)
         (string= (buffer-substring-no-properties (- (point) 2) (point))
                  "<s"))
    (- (point) 2))))

(defun et/org-improvements-insert-src-block ()
  "Insert an Org source block and immediately choose its language.
When point follows a literal <s or <src, remove that trigger first."
  (interactive)
  (let* ((template-start (et/org-improvements--template-start))
         (indent (make-string
                  (save-excursion
                    (goto-char (or template-start (point)))
                    (current-indentation))
                  ?\s)))
    (when template-start
      (delete-region template-start (point)))
    (insert "#+begin_src ")
    (let ((language-start (point)))
      (insert "\n\n" indent "#+end_src")
      (let ((body (copy-marker (1+ language-start) t)))
        (goto-char language-start)
        (et/org-improvements-select-language language-start body)
        body))))

(defun et/org-improvements-tab ()
  "Expand <sTAB into a source block; return non-nil when handled."
  (when (and (derived-mode-p 'org-mode)
             (or (not (fboundp 'org-in-src-block-p))
                 (not (org-in-src-block-p)))
             (et/org-improvements--template-start))
    (et/org-improvements-insert-src-block)
    t))

(add-hook 'org-tab-first-hook #'et/org-improvements-tab)

(provide 'et-org-improvements)
;;; et-org-improvements.el ends here
