;;; modules/config/lsp.el -*- lexical-binding: t; -*-
;; LSP server installers: the emacs_lsp_* script map, eglot
;; registration (guarded pushes + markdown override), and the
;; ensure-or-install functions behind the C-c L hydra.

;; --- LSP Server Installers --------------------------------------------------
;; The emacs_lsp_* scripts under `my/lsp-scripts-dir' install the language
;; servers Eglot uses.  They are all on PATH (the directory is in
;; exec-path), but they are addressed by absolute path here so installs
;; keep working even if PATH changes under a running session.
;;
;; Flow: `my/lsp-ensure-or-prompt' (M-x, or the C-c L hydra defined in
;; modules/hydra/config.el) looks the current major mode up in
;; `my/lsp-server-map': when the server BINARY is on PATH, Eglot starts;
;; when it is missing, the matching emacs_lsp_* SCRIPT runs in the
;; background (*lsp-install* buffer) and Eglot starts itself when the
;; installer exits cleanly.  `my/lsp-active-installs' keeps duplicate
;; runs of the same script from stacking up.
;;
;; Note the deliberate split in each map pair: the car is the binary
;; whose presence decides "installed?", the cdr is the script that
;; provides it.  The binaries are the packages' REAL console scripts,
;; which is not always the package name: `vscode-css-languageserver-bin'
;; ships `css-languageserver', `vscode-json-languageserver' ships
;; `vscode-json-languageserver' (no dash before "server"),
;; `graphql-language-service-cli' ships `graphql-lsp', and pip's
;; `fortran-language-server' package installs `fortls'.

(defvar my/lsp-scripts-dir (expand-file-name "~/workspace/bash-scripts/bin")
  "Directory containing emacs_lsp_* scripts.")

(defvar my/lsp-active-installs (make-hash-table :test #'equal)
  "Tracks currently running installer script names to avoid duplicate runs.")

(defconst my/lsp-server-map
  '((bash-ts-mode            . ("bash-language-server"         . "emacs_lsp_bash"))
    (sh-mode                 . ("bash-language-server"         . "emacs_lsp_bash"))
    (css-ts-mode             . ("css-languageserver"           . "emacs_lsp_css"))
    (css-mode                . ("css-languageserver"           . "emacs_lsp_css"))
    (dockerfile-ts-mode      . ("docker-langserver"            . "emacs_lsp_dockerfile"))
    (dockerfile-mode         . ("docker-langserver"            . "emacs_lsp_dockerfile"))
    (elm-mode                . ("elm-language-server"          . "emacs_lsp_elm"))
    (graphql-mode            . ("graphql-lsp"                  . "emacs_lsp_graphql"))
    (html-ts-mode            . ("html-languageserver"          . "emacs_lsp_html"))
    (mhtml-mode              . ("html-languageserver"          . "emacs_lsp_html"))
    (json-ts-mode            . ("vscode-json-languageserver"   . "emacs_lsp_json"))
    (js-json-mode            . ("vscode-json-languageserver"   . "emacs_lsp_json"))
    (markdown-mode           . ("remark-language-server"       . "emacs_lsp_markdown"))
    (gfm-mode                . ("remark-language-server"       . "emacs_lsp_markdown"))
    (php-mode                . ("intelephense"                 . "emacs_lsp_php"))
    (php-ts-mode             . ("intelephense"                 . "emacs_lsp_php"))
    (purescript-mode         . ("purescript-language-server"   . "emacs_lsp_purescript"))
    (typescript-ts-mode      . ("typescript-language-server"   . "emacs_lsp_typescript"))
    (tsx-ts-mode             . ("typescript-language-server"   . "emacs_lsp_typescript"))
    (typescript-mode         . ("typescript-language-server"   . "emacs_lsp_typescript"))
    (vimscript-mode          . ("vim-language-server"          . "emacs_lsp_vimrc"))
    (vimrc-mode              . ("vim-language-server"          . "emacs_lsp_vimrc"))
    (vue-mode                . ("vls"                          . "emacs_lsp_vue"))
    (vue-ts-mode             . ("vls"                          . "emacs_lsp_vue"))
    (yaml-ts-mode            . ("yaml-language-server"         . "emacs_lsp_yaml"))
    (yaml-mode               . ("yaml-language-server"         . "emacs_lsp_yaml"))
    ;; The remaining emacs_lsp_* scripts on disk: the original snippet
    ;; covered 14 of the 18, these four are the pip-based ones.  Note
    ;; hdl_checker's underscore (console_scripts entry of hdl-checker)
    ;; and that emacs_lsp_hdl's server covers BOTH VHDL and Verilog.
    (python-mode             . ("pyls"                         . "emacs_lsp_python"))
    (python-ts-mode          . ("pyls"                         . "emacs_lsp_python"))
    (cmake-mode              . ("cmake-language-server"        . "emacs_lsp_cmake"))
    (cmake-ts-mode           . ("cmake-language-server"        . "emacs_lsp_cmake"))
    (fortran-mode            . ("fortls"                       . "emacs_lsp_fortran"))
    (f90-mode                . ("fortls"                       . "emacs_lsp_fortran"))
    (vhdl-mode               . ("hdl_checker"                  . "emacs_lsp_hdl"))
    (verilog-mode            . ("hdl_checker"                  . "emacs_lsp_hdl")))
  "Map major modes to (EXECUTABLE . SCRIPT-NAME).")

(with-eval-after-load 'eglot
  ;; Register each mapped mode with eglot.  The guard keeps Emacs 31's
  ;; built-in default whenever the mode is ALREADY a bare key there
  ;; (elm-mode, purescript-mode, vimrc-mode: same server as the map, so
  ;; nothing is lost); list-keyed defaults (e.g. (php-mode phps-mode
  ;; php-ts-mode), (fortran-mode f90-mode)) do NOT match a bare-symbol
  ;; assoc, so those modes get the entry below instead -- which is the
  ;; point: the installers provide these servers, not the defaults'.
  ;; `eglot--lookup-mode' is first-match-wins over the alist and `push'
  ;; prepends, so these entries shadow the defaults.  That is why the
  ;; typescript family carries :language-id explicitly -- a bare push
  ;; would let eglot derive "tsx" for tsx-ts-mode instead of the
  ;; default's "typescriptreact".
  (dolist (entry '((bash-ts-mode       . ("bash-language-server" "start"))
                   (sh-mode            . ("bash-language-server" "start"))
                   (css-ts-mode        . ("css-languageserver" "--stdio"))
                   (css-mode           . ("css-languageserver" "--stdio"))
                   (dockerfile-ts-mode . ("docker-langserver" "--stdio"))
                   (dockerfile-mode    . ("docker-langserver" "--stdio"))
                   (elm-mode           . ("elm-language-server" "--stdio"))
                   (graphql-mode       . ("graphql-lsp" "server" "--method" "stream"))
                   (html-ts-mode       . ("html-languageserver" "--stdio"))
                   (mhtml-mode         . ("html-languageserver" "--stdio"))
                   (json-ts-mode       . ("vscode-json-languageserver" "--stdio"))
                   (js-json-mode       . ("vscode-json-languageserver" "--stdio"))
                   (markdown-mode      . ("remark-language-server" "--stdio"))
                   (gfm-mode           . ("remark-language-server" "--stdio"))
                   (php-mode           . ("intelephense" "--stdio"))
                   (php-ts-mode        . ("intelephense" "--stdio"))
                   (purescript-mode    . ("purescript-language-server" "--stdio"))
                   ((typescript-ts-mode :language-id "typescript")
                    . ("typescript-language-server" "--stdio"))
                   ((tsx-ts-mode :language-id "typescriptreact")
                    . ("typescript-language-server" "--stdio"))
                   ((typescript-mode :language-id "typescript")
                    . ("typescript-language-server" "--stdio"))
                   (vimscript-mode     . ("vim-language-server" "--stdio"))
                   (vimrc-mode         . ("vim-language-server" "--stdio"))
                   (vue-mode           . ("vls"))
                   (vue-ts-mode        . ("vls"))
                   (yaml-ts-mode       . ("yaml-language-server" "--stdio"))
                   (yaml-mode          . ("yaml-language-server" "--stdio"))
                   ;; The pip-based four (mirrors of `my/lsp-server-map'):
                   (python-mode        . ("pyls"))
                   (python-ts-mode     . ("pyls"))
                   (cmake-mode         . ("cmake-language-server"))
                   (cmake-ts-mode      . ("cmake-language-server"))
                   ;; pip's `fortran-language-server' package installs the
                   ;; `fortls' console script -- which happens to be what
                   ;; Emacs 31's default already wants, so this only makes
                   ;; the map and eglot agree explicitly.
                   (fortran-mode       . ("fortls"))
                   (f90-mode           . ("fortls"))
                   (vhdl-mode          . ("hdl_checker"))
                   (verilog-mode       . ("hdl_checker"))))
    (unless (assoc (car entry) eglot-server-programs)
      (push entry eglot-server-programs)))
  ;; One forced override: markdown-mode IS a bare default key (marksman,
  ;; falling back to vscode-markdown-language-server), so the guard above
  ;; keeps it -- but both are absent here, and `my/lsp-server-map'
  ;; installs remark-language-server (built ON unified-language-server,
  ;; which is a library without a console script).  Point the mode at the
  ;; server the installer actually provides, so map, installer and eglot
  ;; agree.
  (setf (alist-get 'markdown-mode eglot-server-programs)
        '("remark-language-server" "--stdio")))

(defun my/lsp--run-installer (script-name bin target-buffer)
  "Run SCRIPT-NAME once, then start Eglot in TARGET-BUFFER if BIN is found.
Returns non-nil only when an installer process was actually started."
  (let ((script (expand-file-name script-name my/lsp-scripts-dir)))
    (cond
     ((gethash script-name my/lsp-active-installs)
      (message "Installer %s is already running." script-name)
      nil)
     ((not (file-executable-p script))
      (message "Installer script not executable: %s" script)
      nil)
     (t
      (puthash script-name t my/lsp-active-installs)
      (let* ((buf (get-buffer-create "*lsp-install*"))
             (proc (start-process (format "lsp-install-%s" script-name) buf script)))
        (set-process-sentinel
         proc
         (lambda (p event)
           (remhash script-name my/lsp-active-installs)
           (cond
            ((string-prefix-p "finished" event)
             (if (zerop (process-exit-status p))
                 (if (and (buffer-live-p target-buffer)
                          (executable-find bin))
                     (with-current-buffer target-buffer
                       (eglot-ensure))
                   ;; Success-with-no-bin: say so instead of silently
                   ;; leaving the user guessing.
                   (message "LSP installer %s finished but '%s' is still not on PATH."
                            script-name bin))
               (message "LSP installer %s exited with status %d."
                        script-name (process-exit-status p))))
            (t
             (message "LSP installer %s ended with: %s"
                      script-name (string-trim event)))))))
      t))))

(defun my/lsp-ensure-or-prompt (&optional mode)
  "Start Eglot if its server exists; otherwise prompt to run its installer script.
MODE defaults to `major-mode'; the LSP hydra passes it explicitly so
servers can be installed from any buffer."
  (interactive)
  (let* ((entry (alist-get (or mode major-mode) my/lsp-server-map))
         (bin (car entry))
         (script-name (cdr entry))
         (origin-buf (current-buffer)))
    (cond
     ((and bin (executable-find bin))
      (eglot-ensure))
     ((and script-name
           (yes-or-no-p (format "LSP '%s' missing. Run %s? " bin script-name)))
      (my/lsp--run-installer script-name bin origin-buf))
     ;; An installer IS configured and the user declined: say that,
     ;; rather than falling through to the not-configured catch-all.
     (script-name
      (message "LSP '%s': skipped installer %s (declined)." bin script-name))
     (t
      (message "No installer configured or '%s' not found on exec-path."
               (or bin major-mode))))))

(defun my/lsp--install-all-missing ()
  "Run the installer script for every server binary that is missing.
No prompts: each missing server's emacs_lsp_* script runs in the
background (the `my/lsp-active-installs' guard makes repeat calls
no-ops).  Eglot is NOT started automatically here -- open a buffer of
the relevant major mode (or use the hydra keys) once the installers
have finished."
  (interactive)
  (let ((pairs nil))
    (dolist (entry my/lsp-server-map)
      (let ((bin (car (cdr entry)))
            (script (cdr (cdr entry))))
        (unless (executable-find bin)
          (push (cons script bin) pairs))))
    ;; NOTE: no nreverse here -- `delete-dups' and `nreverse' are both
    ;; destructive, and reusing the mutated `pairs' for the summary
    ;; message undercounts what was started (the old head ends up
    ;; pointing at the list's tail after nreverse).
    (setq pairs (delete-dups pairs))
    (let (started)
      (dolist (pair pairs)
        (when (my/lsp--run-installer (car pair) (cdr pair) nil)
          (push (car pair) started)))
      (message "LSP: %d installer(s) started%s"
               (length started)
               (cond
                (started (format ": %s" (mapconcat #'car (nreverse started) ", ")))
                (pairs
                 (format " (all %d missing installer(s) already running or not executable)"
                         (length pairs)))
                (t " (nothing missing)"))))))
