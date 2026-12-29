;; -*- lexical-binding: t; -*-
;;; contacts.el - Contact management configuration

;; org-vcard configuration - vCard support.
;; Only `org-vcard-default-language' is real: import/export take a
;; prefix arg and prompt for source/destination, and field mapping runs
;; through styles (`org-vcard-default-style',
;; `org-vcard-styles-languages-mappings') -- not a mapping table.
(after! org-vcard
  (setq org-vcard-default-language "en"))

;; EBDB configuration - Enhanced contact database.
;; `ebdb-sources' (not `ebdb-file'/'ebdb-sources-files') points the
;; database at its storage; EBDB reads .org sources directly, so
;; contacts.org is wired in as a source.  Set sources BEFORE
;; `ebdb-initialize'.
(after! ebdb
  (setq ebdb-sources
        (list (expand-file-name "~/Documents/org/contacts/ebdb")
              (expand-file-name "~/Documents/org/contacts/contacts.org")))
  (ebdb-initialize)
  ;; Enable EBDB completion in org-mode
  (setq ebdb-complete-mail t))

;; Contact capture: org-capture-contacts routes to the "c" capture
;; template.  (Definition moved here from modules/hydra/config.el --
;; the keybinding has always lived in this module.)
(defun org-capture-contacts ()
  "Create a new contact entry."
  (interactive)
  (org-capture nil "c"))

;; The "c" template itself.  doom's org module installs its default
;; template list on `org-load-hook'; org-capture requires org, so a
;; with-eval-after-load block always lands after the defaults.  Guarded
;; against re-application on config reloads.
(with-eval-after-load 'org-capture
  (unless (seq-some (lambda (tpl) (equal (car-safe tpl) "c"))
                    org-capture-templates)
    (setq org-capture-templates
          (append org-capture-templates
                  '(("c" "Contact" entry
                     (file+headline "~/Documents/org/contacts/contacts.org"
                                    "Contacts")
                     "* %?\n:PROPERTIES:\n:FULL_NAME: \n:EMAIL: \n:TEL: \n:END:\n%U"))))))

;; Keybindings for contacts -- scoped to org buffers: the fork's global
;; C-c c "code" prefix shadowed these as global bindings (outside org,
;; C-c c c is compile).  The C-c b hydra stays the global entry point.
(after! org
  (map! :map org-mode-map
        :desc "Create contact"  "C-c c c" #'org-capture-contacts
        :desc "Import vCard"    "C-c c i" #'org-vcard-import
        :desc "Export vCard"    "C-c c e" #'org-vcard-export
        :desc "Search contacts" "C-c c s" #'ebdb))