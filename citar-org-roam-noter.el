;;; citar-org-roam-noter.el --- Add NOTER_DOCUMENT to citar-org-roam notes -*- lexical-binding: t; -*-

;; Author: Hermes Agent for Andre Rodrigues
;; Keywords: org-roam, citar, org-noter
;; Package-Requires: ((emacs "27.1"))

;;; Commentary:
;;
;; Small helper for the workflow:
;;   citar-open -> create Org-Roam note -> optionally add org-noter PDF property.
;;
;; `citar-org-roam' can choose capture templates and pass BibTeX fields into
;; templates, but it does not ship a built-in option that: finds only associated
;; PDFs, handles multiple/no files, and asks before adding `NOTER_DOCUMENT'.
;;
;; This module advises `citar-org-roam--create-capture-note'.  After a new note is
;; created, it asks Citar for associated files via `citar-get-files', keeps only
;; existing PDFs, prompts the user, and writes:
;;
;;   :NOTER_DOCUMENT: /absolute/path/to/file.pdf
;;
;; at the current Org heading/file using `org-set-property'.
;;
;; Installation in Doom Emacs, for example:
;;
;;   (load "/path/to/citar-org-roam-noter.el")
;;   (with-eval-after-load 'citar-org-roam
;;     (citar-org-roam-noter-mode 1))
;;
;; If copied to your Doom config directory or load-path:
;;
;;   (require 'citar-org-roam-noter)
;;   (with-eval-after-load 'citar-org-roam
;;     (citar-org-roam-noter-mode 1))
;;
;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'org)

(defgroup citar-org-roam-noter nil
  "Integrate citar-org-roam reference notes with org-noter."
  :group 'citar
  :group 'org-noter)

(defcustom citar-org-roam-noter-ask-before-adding t
  "Whether to ask before adding `NOTER_DOCUMENT' to a new note.

When nil, add automatically if there is exactly one PDF.  If there are multiple
PDFs, the user is still asked which one to use."
  :type 'boolean
  :group 'citar-org-roam-noter)

(defcustom citar-org-roam-noter-overwrite-existing nil
  "Whether to offer replacing an existing `NOTER_DOCUMENT' property."
  :type 'boolean
  :group 'citar-org-roam-noter)

(defcustom citar-org-roam-noter-property "NOTER_DOCUMENT"
  "Org property used by org-noter to locate the document."
  :type 'string
  :group 'citar-org-roam-noter)

(defun citar-org-roam-noter--hash-get-list (key table)
  "Return KEY's value in hash TABLE as a list, or nil."
  (when (hash-table-p table)
    (let ((value (gethash key table)))
      (cond
       ((null value) nil)
       ((listp value) value)
       (t (list value))))))

(defun citar-org-roam-noter--pdf-p (file)
  "Return non-nil if FILE names an existing PDF."
  (and (stringp file)
       (string-equal (downcase (or (file-name-extension file) "")) "pdf")
       (file-exists-p (substitute-in-file-name file))))

(defun citar-org-roam-noter-pdfs-for-citekey (citekey)
  "Return existing PDF files associated with CITEKEY according to Citar."
  (unless (fboundp 'citar-get-files)
    (user-error "`citar-get-files' is unavailable; load citar first"))
  (let* ((files-table (citar-get-files citekey))
         (files (citar-org-roam-noter--hash-get-list citekey files-table)))
    (delete-dups
     (mapcar #'file-truename
             (seq-filter #'citar-org-roam-noter--pdf-p files)))))

(defun citar-org-roam-noter--choose-pdf (citekey pdfs)
  "Ask which of PDFS should be used for CITEKEY and return it, or nil."
  (pcase (length pdfs)
    (0 nil)
    (1 (let ((pdf (car pdfs)))
         (if (or (not citar-org-roam-noter-ask-before-adding)
                 (y-or-n-p (format "Add NOTER_DOCUMENT for %s? %s "
                                   citekey (abbreviate-file-name pdf))))
             pdf
           nil)))
    (_ (let ((choice (completing-read
                      (format "PDF for NOTER_DOCUMENT (%s): " citekey)
                      (mapcar #'abbreviate-file-name pdfs)
                      nil t)))
         (when (and choice (not (string-empty-p choice)))
           (expand-file-name choice))))))

(defun citar-org-roam-noter--goto-note-heading ()
  "Move point to a sensible heading for setting Org properties.

Reference notes in this setup may be either a whole file with only #+title, or a
file containing a first heading.  `org-set-property' needs a heading, so create a
minimal heading if the note has none."
  (goto-char (point-min))
  (unless (org-before-first-heading-p)
    ;; Already inside or before a heading; `org-back-to-heading' is safe if there
    ;; is a heading at/after point.
    (ignore-errors (org-back-to-heading t)))
  (unless (org-at-heading-p)
    (if (re-search-forward org-heading-regexp nil t)
        (org-back-to-heading t)
      (goto-char (point-max))
      (unless (bolp) (insert "\n"))
      (insert "* Notes\n")
      (forward-line -1))))

(defun citar-org-roam-noter-add-property-for-citekey (citekey &optional ask)
  "Add `NOTER_DOCUMENT' for CITEKEY to the current Org note, when possible.

With optional ASK non-nil, ask even if `citar-org-roam-noter-ask-before-adding'
is nil.  This function is also interactive for repairing existing notes."
  (interactive
   (list (read-string "Citekey: ") current-prefix-arg))
  (unless (derived-mode-p 'org-mode)
    (user-error "Current buffer is not an Org buffer"))
  (let* ((pdfs (citar-org-roam-noter-pdfs-for-citekey citekey))
         (citar-org-roam-noter-ask-before-adding
          (or ask citar-org-roam-noter-ask-before-adding))
         (pdf (citar-org-roam-noter--choose-pdf citekey pdfs)))
    (cond
     ((null pdf)
      (message "No NOTER_DOCUMENT added for %s" citekey)
      nil)
     (t
      (save-excursion
        (citar-org-roam-noter--goto-note-heading)
        (let ((existing (org-entry-get nil citar-org-roam-noter-property)))
          (cond
           ((and existing (not (string-empty-p existing))
                 (not citar-org-roam-noter-overwrite-existing))
            (message "%s already exists: %s" citar-org-roam-noter-property existing)
            nil)
           ((and existing (not (string-empty-p existing))
                 citar-org-roam-noter-overwrite-existing
                 (not (y-or-n-p (format "Replace existing %s? "
                                        citar-org-roam-noter-property))))
            nil)
           (t
            (org-set-property citar-org-roam-noter-property pdf)
            (when buffer-file-name
              (save-buffer))
            (message "Added %s: %s" citar-org-roam-noter-property
                     (abbreviate-file-name pdf))
            pdf))))))))

(defun citar-org-roam-noter--after-create-note (citekey _entry)
  "Advice run after `citar-org-roam--create-capture-note' for CITEKEY."
  ;; Avoid surprising prompts in batch/noninteractive runs.
  (when (and (not noninteractive)
             (derived-mode-p 'org-mode))
    (condition-case err
        (citar-org-roam-noter-add-property-for-citekey citekey)
      (error
       (message "citar-org-roam-noter: could not add NOTER_DOCUMENT: %s"
                (error-message-string err))))))

;;;###autoload
(define-minor-mode citar-org-roam-noter-mode
  "Automatically offer to add `NOTER_DOCUMENT' to new citar-org-roam notes."
  :global t
  :group 'citar-org-roam-noter
  (if citar-org-roam-noter-mode
      (advice-add 'citar-org-roam--create-capture-note
                  :after #'citar-org-roam-noter--after-create-note)
    (advice-remove 'citar-org-roam--create-capture-note
                   #'citar-org-roam-noter--after-create-note)))

(provide 'citar-org-roam-noter)
;;; citar-org-roam-noter.el ends here
