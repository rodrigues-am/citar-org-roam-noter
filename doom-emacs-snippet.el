;;; Doom Emacs configuration for citar-org-roam-noter

;; Add this to ~/.doom.d/packages.el or the packages.el managed by your Nix/Doom setup:
(package! citar-org-roam-noter
  :recipe (:host github
           :repo "rodrigues-am/citar-org-roam-noter"
           :files ("citar-org-roam-noter.el")))

;; Then run from shell:
;;   doom sync

;; Add this to config.el/config.org:
(use-package! citar-org-roam-noter
  :after (citar citar-org-roam org)
  :custom
  ;; Ask before adding NOTER_DOCUMENT when exactly one PDF is found.
  (citar-org-roam-noter-ask-before-adding t)
  ;; Preserve existing NOTER_DOCUMENT properties by default.
  (citar-org-roam-noter-overwrite-existing nil)
  :config
  (citar-org-roam-noter-mode 1))

;; Optional: if you also configure Citar library paths, Citar can find PDFs
;; even when a BibTeX entry lacks a file field. Example:
;; (after! citar
;;   (setq citar-library-paths '("~/Zotero/storage")
;;         citar-library-paths-recursive t
;;         citar-library-file-extensions '("pdf")))
