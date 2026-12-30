;;; hydra/config.el --- Obsidian hydra menu -*- lexical-binding: t; -*-

;; Main Obsidian Hydra
;; NOTE: org-capture-contacts is defined in modules/contacts/config.el,
;; next to the keybinding that calls it.
(defhydra my/obsidian-hydra (:hint nil :exit t)
  "
Obsidian Menu

CONTACTS               CALENDAR                                    MIND MAPS
  c c: create            a c: calendar view                          m g: from note
  c i: import vCard      a s: sync CalDAV                            m p: render PNG
  c e: export vCard                                                  m s: render SVG
  c s: search                                                        m f: save diagram
                                                                     m b: open in browser
                                                                     m o: open directory

QUIT
  q: quit hydra
"
  ("q" nil :exit t)

  ;; Contacts - prefix c
  ("c c" org-capture-contacts)
  ("c i" org-vcard-import)
  ("c e" org-vcard-export)
  ("c s" ebdb)

  ;; Calendar - prefix a
  ("a c" calendar)
  ("a s" org-caldav-sync)

  ;; Mind Maps - prefix m (in-note Mermaid mind maps; generators in
  ;; modules/config/obsidian.el)
  ("m g" my/obsidian-mindmap-from-note)
  ("m p" (lambda () (interactive) (my/markdown-mermaid-render "png")))
  ("m s" my/markdown-diagram-view)
  ("m f" my/markdown-diagram-save-as)
  ("m b" my/markdown-diagram-open-in-browser)
  ("m o" (lambda () (interactive) (find-file "~/Documents/org/mindmaps/"))))

;; Global keybinding for the Obsidian hydra
(global-set-key (kbd "C-c b") 'my/obsidian-hydra/body)

;; LSP Servers Hydra -- ensure-or-install the language servers Eglot can
;; use.  Every head calls `my/lsp-ensure-or-prompt' (modules/config/lsp.el)
;; with the server's canonical major mode: when the binary is on PATH, Eglot
;; starts; when it is missing, the matching emacs_lsp_* script (all of
;; them on PATH -- see `my/lsp-scripts-dir') runs in the background and
;; Eglot starts itself when the installer exits cleanly.  "a" runs every
;; missing installer at once, no prompts.
(defhydra my/lsp-hydra (:hint nil :exit t)
  "
LSP Servers -- ensure Eglot, run installers when missing

  b bash          f fortran       m markdown      t typescript
  c css           g graphql       p php           v vim
  d dockerfile    h html          r purescript    w vue
  e elm           j json          y yaml          P python

  C cmake         H hdl (VHDL/Verilog)
  a install ALL missing servers
  q quit

  (`my/lsp-server-map' in modules/config/lsp.el is the single source of truth)
"
  ("q" nil :exit t)
  ("a" my/lsp--install-all-missing)
  ("b" (lambda () (interactive) (my/lsp-ensure-or-prompt 'bash-ts-mode)))
  ("c" (lambda () (interactive) (my/lsp-ensure-or-prompt 'css-ts-mode)))
  ("d" (lambda () (interactive) (my/lsp-ensure-or-prompt 'dockerfile-ts-mode)))
  ("e" (lambda () (interactive) (my/lsp-ensure-or-prompt 'elm-mode)))
  ("f" (lambda () (interactive) (my/lsp-ensure-or-prompt 'fortran-mode)))
  ("g" (lambda () (interactive) (my/lsp-ensure-or-prompt 'graphql-mode)))
  ("h" (lambda () (interactive) (my/lsp-ensure-or-prompt 'html-ts-mode)))
  ("j" (lambda () (interactive) (my/lsp-ensure-or-prompt 'json-ts-mode)))
  ("m" (lambda () (interactive) (my/lsp-ensure-or-prompt 'markdown-mode)))
  ("p" (lambda () (interactive) (my/lsp-ensure-or-prompt 'php-mode)))
  ("r" (lambda () (interactive) (my/lsp-ensure-or-prompt 'purescript-mode)))
  ("t" (lambda () (interactive) (my/lsp-ensure-or-prompt 'typescript-ts-mode)))
  ("v" (lambda () (interactive) (my/lsp-ensure-or-prompt 'vimscript-mode)))
  ("w" (lambda () (interactive) (my/lsp-ensure-or-prompt 'vue-mode)))
  ("y" (lambda () (interactive) (my/lsp-ensure-or-prompt 'yaml-mode)))
  ("C" (lambda () (interactive) (my/lsp-ensure-or-prompt 'cmake-ts-mode)))
  ("H" (lambda () (interactive) (my/lsp-ensure-or-prompt 'vhdl-mode)))
  ("P" (lambda () (interactive) (my/lsp-ensure-or-prompt 'python-mode))))

;; Global keybinding for the LSP hydra (C-c b is taken by my/obsidian-hydra)
(global-set-key (kbd "C-c L") 'my/lsp-hydra/body)
