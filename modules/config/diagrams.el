;;; modules/config/diagrams.el -*- lexical-binding: t; -*-
;; Diagrams and charts: Mermaid/Vega extraction, mmdc and vl-convert
;; resolution, rendering, the offline markdown-preview interceptor, the
;; Org-to-Gantt exporter, and the mermaid-mode/json-mode/markdown-mode/
;; org-mode keybindings.  SVG is the preferred output format
;; (preview refs, Gantt export, mermaid-mode's own compile path);
;; PNG stays one key away in the interactive viewers.

;; --- Diagrams and Charts (Markdown / Mermaid / Vega) ---
;; NOTE: `markdown-command' is owned by the Doom markdown module
;; (`+markdown-compile` tries marked first, then pandoc/multimarkdown/markdown).

(defun my/extract-inner-mermaid-block ()
  "Extract and return the raw inner text of the fenced Mermaid block at point."
  (interactive)
  (let ((orig-point (point))
        block-start block-end)
    (save-excursion
      ;; 1. Locate the inner block start (scan upward)
      (goto-char orig-point)
      (end-of-line) ; Ensures match if cursor is sitting on the opening fence line itself
      (if (re-search-backward "^[ \t]*```mermaid[ \t]*$" nil t)
          (progn
            (forward-line 1)
            (beginning-of-line)
            (setq block-start (point)))
        (user-error "Could not find matching opening ```mermaid fence"))

      ;; 2. Locate the inner block end (scan downward)
      (goto-char orig-point)
      (forward-line 1)
      (if (re-search-forward "^[ \t]*```[ \t]*$" nil t)
          (progn
            (beginning-of-line)
            (setq block-end (point)))
        (user-error "Could not find matching closing ``` fence"))

      ;; 3. Extract and return the clean string payload
      (if (and block-start block-end (< block-start block-end))
          (let ((inner-content (buffer-substring-no-properties block-start block-end)))
            (message "Successfully extracted inner Mermaid block.")
            inner-content)
        (user-error "Calculated block markers are invalid or empty")))))

(defun my/extract-inner-vega-block ()
  "Extract and return the raw inner text of the fenced Vega block at point."
  (interactive)
  (let ((orig-point (point))
        block-start block-end)
    (save-excursion
      ;; 1. Locate the inner block start (scan upward)
      (goto-char orig-point)
      (end-of-line) ; Ensures match if cursor is sitting on the opening fence line itself
      (if (re-search-backward "^[ \t]*```\\(?:vega-lite\\|vega\\)[ \t]*$" nil t)
          (progn
            (forward-line 1)
            (beginning-of-line)
            (setq block-start (point)))
        (user-error "Could not find matching opening ```vega fence"))

      ;; 2. Locate the inner block end (scan downward)
      (goto-char orig-point)
      (forward-line 1)
      (if (re-search-forward "^[ \t]*```[ \t]*$" nil t)
          (progn
            (beginning-of-line)
            (setq block-end (point)))
        (user-error "Could not find matching closing ``` fence"))

      ;; 3. Extract and return the clean string payload
      (if (and block-start block-end (< block-start block-end))
          (let ((inner-content (buffer-substring-no-properties block-start block-end)))
            (message "Successfully extracted inner Vega block.")
            inner-content)
        (user-error "Calculated block markers are invalid or empty")))))

(defun my/mmdc-base-command ()
  "Return the mmdc invocation prefix, honoring `mermaid-mode' settings.

Single source of truth for every mmdc call in this config: uses
`mermaid-mmdc-location' (falls back to PATH) and `mermaid-flags'.
A leading ~ in the location (the bash convention) is expanded to
the home directory here: this config's shell call sites would
survive an unquoted ~ (bash expands it), but shell-quoting freezes
it, and the package's own call-process path has no shell to expand
it at all."
  (require 'mermaid-mode nil t)
  ;; Prefer a fresh PATH lookup: `mermaid-mmdc-location' is resolved once
  ;; when mermaid-mode loads (the after! block below), so a mid-session
  ;; mmdc install would otherwise need a restart to be picked up.
  (let ((loc (or (executable-find "mmdc")
                 (if (and (boundp 'mermaid-mmdc-location) mermaid-mmdc-location)
                     mermaid-mmdc-location
                   "mmdc"))))
    (string-trim
     (format "%s %s"
             ;; Conditional on a leading ~: a bare expand-file-name
             ;; would also resolve relative names ("docker", "mmdc")
             ;; against `default-directory', which is not wanted.
             (if (string-prefix-p "~" loc) (expand-file-name loc) loc)
             (and (boundp 'mermaid-flags) mermaid-flags)))))

(defun my/markdown-mermaid-render (ext)
  "Extract the Mermaid/Mermaid-Lite code block at point, compile to
EXT (\"png\" or \"svg\") with mmdc, and display it in *Mermaid View*."
  (interactive)
  (let ((mermaid-str nil)
        ;; Displayed images are re-read on every redisplay, so this one
        ;; goes to the persistent cache dir (swept by
        ;; `my/markdown--sweep-cache') instead of /tmp, and is kept.
        ;; The .mmd input is scratch: /tmp, deleted once mmdc reads it.
        (img-file (make-temp-file (expand-file-name "emacs-mermaid-"
                                                    my/markdown-cache-dir)
                                  nil (concat "." ext)))
        (mmd-file (make-temp-file "emacs-mermaid-" nil ".mmd")))

    ;; 1. Context Detection
    (cond
     ;; Scenario A: Inside a Markdown buffer (Using outsourced clean function)
     ((derived-mode-p 'markdown-mode)
      (unless (markdown-code-block-at-point-p)
        ;; `markdown-code-block-at-point-p' relies on fontification, but
        ;; jit-lock defers it until redisplay -- freshly inserted blocks
        ;; (see `my/obsidian-mindmap-from-note') and batch sessions are
        ;; not fontified yet.  Fontify once and re-check; the extractor
        ;; itself is pure regex/point scanning.
        (font-lock-ensure))
      (if (markdown-code-block-at-point-p)
          (setq mermaid-str (my/extract-inner-mermaid-block))
        (user-error "Cursor is not pointing inside a code block")))

     ;; Scenario B: Fallback to pure mermaid buffer logic
     ((derived-mode-p 'mermaid-mode)
      (setq mermaid-str (buffer-substring-no-properties (point-min) (point-max))))

     (t (user-error "Unsupported buffer environment mode")))

    ;; 2. The Core Compilation Pipeline
    (when (and mermaid-str (not (string-empty-p (string-trim mermaid-str))))
      (with-temp-buffer
        (insert mermaid-str)
        (write-region (point-min) (point-max) mmd-file nil 'silent))

      (let ((shell-command-switch "-ic"))
        (shell-command (format "export PUPPETEER_ARROW_ARGS='[\"--no-sandbox\", \"--disable-setuid-sandbox\"]'; %s -i %s -o %s -b transparent"
                               (my/mmdc-base-command)
                               (shell-quote-argument mmd-file)
                               (shell-quote-argument img-file))))
      (delete-file mmd-file)

      ;; 3. Native Buffer Presentation
      (let ((buf (get-buffer-create "*Mermaid View*")))
        (with-current-buffer buf
          (read-only-mode -1)
          (erase-buffer)
          (let ((img (create-image img-file (intern ext) nil)))
            (insert-image img))
          (read-only-mode 1))
        (display-buffer buf))
      )))

(defun my/markdown-mermaid-view-png ()
  "Extract the Mermaid/Mermaid-Lite code block at point, compile to PNG, and display it."
  (interactive)
  (my/markdown-mermaid-render "png"))

(defun my/markdown-mermaid-view-svg ()
  "Extract the Mermaid/Mermaid-Lite code block at point, compile to SVG, and display it."
  (interactive)
  (my/markdown-mermaid-render "svg"))

;; --- Vega: ensuring vl-convert ---
;; The Vega pipeline shells out to `vl-convert' (bash-scripts'
;; install_vega installs it: an idempotent `cargo install vl-convert
;; --locked').  When the binary is missing the config acts on it --
;; proactively, the way `my/lsp--run-installer' handles a missing LSP
;; server: the installer script starts in the background
;; (*vega-install*), the current action degrades gracefully, and the
;; sentinel advises when to retry.

(defvar my/vega-active-install nil
  "Non-nil while the background `install_vega' process is running.")

(defun my/vega--run-installer ()
  "Run the bash-scripts `install_vega' once, in the background.
A repeat call while one is running is a no-op; the sentinel reports
the outcome in the echo area."
  (cond
   (my/vega-active-install
    (message "install_vega is already running -- see *vega-install*."))
   ((not (executable-find "install_vega"))
    (message "vl-convert missing and no install_vega on PATH -- \
install it manually: cargo install vl-convert --locked"))
   (t
    (setq my/vega-active-install t)
    (let ((proc (start-process "vega-install"
                               (get-buffer-create "*vega-install*")
                               "install_vega")))
      (message "vl-convert missing -- install_vega started in the background (*vega-install*).")
      (set-process-sentinel
       proc
       (lambda (p event)
         (setq my/vega-active-install nil)
         (cond
          ((and (string-prefix-p "finished" event)
                (zerop (process-exit-status p))
                (executable-find "vl-convert"))
           (message "vl-convert installed -- retry the Vega command."))
          ((string-prefix-p "finished" event)
           (message "install_vega finished but vl-convert is still missing -- see *vega-install*."))
          (t
           (message "install_vega ended with: %s" (string-trim event))))))))))

(defun my/vega--ensure ()
  "Return non-nil when `vl-convert' is usable; otherwise NIL.
When missing, `my/vega--run-installer' has been (or is being)
started -- the echo-area message says which -- and callers degrade
for this action: `my/markdown-vega-view-png' raises a retryable
user-error, and the offline preview leaves the Vega blocks as
source (the NEXT preview renders them)."
  (if (executable-find "vl-convert")
      t
    (my/vega--run-installer)
    nil))

(require 'json)

(defun my/vega--lite-spec-p (spec)
  "Return non-nil when SPEC (a Vega-family JSON string) is Vega-Lite.
Plain Vega specs carry a top-level `marks' array; Vega-Lite carries
`mark'/`encoding' (or a composite operator) and never `marks'.
Unparseable specs default to Vega-Lite, the common case here."
  (condition-case nil
      (not (gethash "marks" (json-parse-string spec :object-type 'hash-table)))
    (error t)))

(defun my/vega--vl2svg (spec)
  "Return the vl-convert subcommand that compiles SPEC to SVG:
`vg2svg' for plain Vega specs, `vl2svg' for Vega-Lite specs."
  (if (my/vega--lite-spec-p spec) "vl2svg" "vg2svg"))

(defun my/markdown-vega-view-render (ext)
  "Extract the Vega/Vega-Lite code block at point, compile to
EXT (\"png\" or \"svg\") with vl-convert, and display it in *Vega View*."
  (interactive)
  ;; 0. Binary check: proactively starts install_vega when missing.
  (unless (my/vega--ensure)
    (user-error "vl-convert missing -- see *vega-install* (or the message above); retry once it finishes"))
  (let ((vega-str nil)
        (vega-file (make-temp-file "emacs-vega-" nil ".json"))
        ;; The displayed chart is re-read on every redisplay: cache dir
        ;; (not /tmp), kept and swept by `my/markdown--sweep-cache'.
        ;; The .json spec is scratch and is deleted below.
        (png-file  (make-temp-file (expand-file-name "emacs-vega-"
                                                     my/markdown-cache-dir)
                                   nil ".png"))
        (svg-file  (make-temp-file (expand-file-name "emacs-vega-"
                                                     my/markdown-cache-dir)
                                   nil ".svg")))

    ;; 1. Context Detection
    (cond
     ;; Scenario A: Inside a Markdown buffer (Using outsourced clean function)
     ((derived-mode-p 'markdown-mode)
      ;; `markdown-code-block-at-point-p' relies on fontification, but
      ;; jit-lock defers it until redisplay -- freshly inserted blocks
      ;; and batch sessions are not fontified yet (mirrors the mermaid
      ;; path).  Fontify once and re-check.
      (unless (markdown-code-block-at-point-p)
        (font-lock-ensure))
      (if (markdown-code-block-at-point-p)
          (setq vega-str (my/extract-inner-vega-block))
        (user-error "Cursor is not pointing inside a code block")))

     ;; Scenario B: Fallback to pure JSON buffer logic
     ((derived-mode-p 'json-mode)
      (setq vega-str (buffer-substring-no-properties (point-min) (point-max))))

     (t (user-error "Unsupported buffer environment mode")))

    ;; 2. The Core Compilation Pipeline
    (when (and vega-str (not (string-empty-p (string-trim vega-str))))
      (with-temp-buffer
        (insert vega-str)
        (write-region (point-min) (point-max) vega-file nil 'silent))

      ;; Vega-Lite specs compile through vl2svg, plain Vega specs
      ;; through vg2svg (see `my/vega--lite-spec-p').
      (shell-command (format "vl-convert %s -i %s -o %s"
                             (my/vega--vl2svg vega-str)
                             (shell-quote-argument vega-file)
                             (shell-quote-argument svg-file)))
      (delete-file vega-file)

      (let ((out-file (if (equal ext "png") png-file svg-file)))
        (if (equal ext "png")
            (progn
              (shell-command (format "vl-convert svg2png -i %s -o %s"
                                     (shell-quote-argument svg-file)
                                     (shell-quote-argument png-file)))
              (delete-file svg-file))
          (delete-file png-file))

        ;; 3. Native Buffer Presentation
        (let ((buf (get-buffer-create "*Vega View*")))
          (with-current-buffer buf
            (read-only-mode -1)
            (erase-buffer)
            (let ((img (create-image out-file (intern ext) nil)))
              (insert-image img))
            (read-only-mode 1))
          (display-buffer buf))
        ))))

(defun my/markdown-vega-view-png ()
  "Extract the Vega/Vega-Lite code block at point, compile to PNG, and display it."
  (interactive)
  (my/markdown-vega-view-render "png"))

(defun my/markdown-vega-view-svg ()
  "Extract the Vega/Vega-Lite code block at point, compile to SVG, and display it."
  (interactive)
  (my/markdown-vega-view-render "svg"))

;; SVG is the preferred format, so it takes the default (lowercase)
;; keys; PNG stays one key up.
(after! json-mode
  (map! :map json-mode-map
        :localleader
        :desc "View Vega Chart (SVG)" "v" #'my/markdown-vega-view-svg
        :desc "View Vega Chart (PNG)" "V" #'my/markdown-vega-view-png))

(after! markdown-mode
  (map! :map markdown-mode-map
        :localleader
        :desc "View Embedded Vega (SVG)"    "v" #'my/markdown-vega-view-svg
        :desc "View Embedded Vega (PNG)"    "V" #'my/markdown-vega-view-png
        :desc "View Embedded Mermaid (SVG)" "d" #'my/markdown-mermaid-view-svg
        :desc "View Embedded Mermaid (PNG)" "D" #'my/markdown-mermaid-view-png))

(defvar my/markdown-cache-dir
    (expand-file-name "markdown-diagrams" doom-cache-dir)
  "Cache directory for the diagram images written during offline previews.
The interactive viewers (Mermaid/Vega/Gantt) display their output
from here too: a displayed image is re-read on every redisplay, so
it must outlive the command that created it.  Lives under Doom's
cache home (`doom-cache-dir'): images survive Emacs restarts, and
/tmp's tmpfs wipes no longer orphan them.  A startup sweep deletes
files older than `my/markdown-cache-days' so growth stays bounded.")

(defvar my/markdown-cache-days 7
  "Delete cached diagram images older than this many days, at startup.")

(defun my/markdown--sweep-cache ()
  "Delete files in `my/markdown-cache-dir' older than `my/markdown-cache-days'."
  (when (file-directory-p my/markdown-cache-dir)
    (dolist (f (directory-files my/markdown-cache-dir t "\\.\\(?:svg\\|png\\)\\'"))
      (when (< (float-time (nth 5 (file-attributes f)))
               (- (float-time) (* 86400 my/markdown-cache-days)))
        (ignore-errors (delete-file f))))))

;; The preview filter's and the interactive viewers' make-temp-file
;; calls write into the cache dir; make sure it exists.
(unless (file-directory-p my/markdown-cache-dir)
  (make-directory my/markdown-cache-dir t))
(add-hook 'after-init-hook #'my/markdown--sweep-cache)

(defun my/markdown-filter-compile-embedded-blocks (string)
  "Processor that transforms both Vega and Mermaid code blocks into inline SVG references."
  (let ((processed-str string)
        (start-pos 0))

    ;; ==========================================
    ;; LOOP 1: Process Vega & Vega-Lite Blocks
    ;; ==========================================
    ;; Needs vl-convert: `my/vega--ensure' kicks off install_vega in
    ;; the background when it is missing; the blocks then pass through
    ;; as source and the NEXT preview renders them.
    (let ((vega-ready (my/vega--ensure)))
      (when vega-ready
        (while (string-match "^\\([ \t]*\\)```\\(?:vega-lite\\|vega\\)\n\\(\\(?:.\\|\n\\)*?\\)```" processed-str start-pos)
          (let* ((indent (match-string 1 processed-str))
                 (vega-code (match-string 2 processed-str))
                 (svg-file (make-temp-file (expand-file-name "emacs-vega-local-"
                                                            my/markdown-cache-dir)
                                           nil ".svg"))
                 (replacement-link ""))

            ;; Compile the spec to SVG: vl2svg for Vega-Lite, vg2svg
            ;; for plain Vega (see `my/vega--lite-spec-p').  vl-convert
            ;; 1.9 takes -i/-o paths (no stdin pipe), so stage the spec
            ;; in a temp file first.
            (let ((json-file (make-temp-file "emacs-vega-local-" nil ".json")))
              (with-temp-buffer
                (insert vega-code)
                (write-region (point-min) (point-max) json-file nil 'silent))
              (shell-command (format "vl-convert %s -i %s -o %s"
                                     (my/vega--vl2svg vega-code)
                                     (shell-quote-argument json-file)
                                     (shell-quote-argument svg-file)))
              (delete-file json-file))

            (setq replacement-link (format "\n%s![Vega Chart](file://%s)\n" indent svg-file))
            (setq processed-str (replace-match replacement-link t t processed-str))
            (setq start-pos (+ (match-beginning 0) (length replacement-link))))))
      (unless vega-ready
        (when (string-match "^[ \t]*```\\(?:vega-lite\\|vega\\)\n" string)
          (message "Vega blocks left as source -- vl-convert not ready (see *vega-install*); the NEXT preview renders them."))))

    ;; Reset cursor position for the second parsing engine sweep
    (setq start-pos 0)

    ;; ==========================================
    ;; LOOP 2: Process Mermaid Syntax Blocks
    ;; ==========================================
    (while (string-match "^\\([ \t]*\\)```mermaid\n\\(\\(?:.\\|\n\\)*?\\)```"
                         processed-str start-pos)
      (let* ((indent (match-string 1 processed-str))
             (mermaid-code (match-string 2 processed-str))
             (tmp-mmd-file (make-temp-file "emacs-mermaid-local-" nil ".mmd"))
             (svg-file (make-temp-file (expand-file-name "emacs-mermaid-local-"
                                                        my/markdown-cache-dir)
                                       nil ".svg"))
             (replacement-link ""))

        ;; Save raw text block context to a temporary definition layout file
        (with-temp-buffer
          (insert mermaid-code)
          (write-region (point-min) (point-max) tmp-mmd-file nil 'silent))

        ;; Execute the local mermaid-cli binary pipeline tool natively
        ;; Note: We set background transparent (-b transparent) to cleanly blend with browser theme modes
        (shell-command (format "%s -i %s -o %s -b transparent"
                               (my/mmdc-base-command)
                               (shell-quote-argument tmp-mmd-file)
                               (shell-quote-argument svg-file)))
        (delete-file tmp-mmd-file)

        (setq replacement-link (format "\n%s![Mermaid Chart](file://%s)\n" indent svg-file))
        (setq processed-str (replace-match replacement-link t t processed-str))
        (setq start-pos (+ (match-beginning 0) (length replacement-link)))))

    processed-str))

;; --- Safe Offline Preview Interceptor Engine ---

(defun my/markdown-preview-offline-embedded-advice (orig-fun &rest args)
  "Intercept markdown-preview to process both Vega and Mermaid blocks safely inside a clean workspace container."
  (let* ((original-buffer (current-buffer))
         (original-file (buffer-file-name))
         (working-buf (generate-new-buffer " *markdown-embedded-export*")))
    (unwind-protect
        (progn
          (with-current-buffer working-buf
            (insert-buffer-substring-no-properties original-buffer)
            (markdown-mode)
            (setq buffer-file-name original-file)

            ;; Execute the dual-loop text transformer sequence
            (let ((modified-text (my/markdown-filter-compile-embedded-blocks (buffer-string))))
              (erase-buffer)
              (insert modified-text))

            (apply orig-fun args)))

      (when (buffer-live-p working-buf)
        (kill-buffer working-buf)))))

;; Re-attach cleanly on config reloads
(advice-remove 'markdown-preview #'my/markdown-preview-offline-embedded-advice)

;; Attach the new multi-engine pipeline to the preview handler
(advice-add 'markdown-preview :around #'my/markdown-preview-offline-embedded-advice)

;; --- Org to Gantt ---
;; Org stays the source of truth (SCHEDULED/DEADLINE planning lines)
;; and the chart is a generated artifact: `my/org-gantt-export'
;; renders the current buffer's planned headlines to a Gantt chart in
;; *Vega View*.  Bars span SCHEDULED->DEADLINE; a lone date gets a
;; one-day bar; DONE headlines get their own colour; the crimson rule
;; marks today.

(defun my/org-gantt--day-after (date)
  "Return DATE (YYYY-MM-DD) shifted one day forward, as YYYY-MM-DD.
Anchored at noon UTC, so the shift is immune to DST edges."
  (let* ((n (mapcar #'string-to-number (split-string date "-")))
         (tm (encode-time 0 0 12 (nth 2 n) (nth 1 n) (nth 0 n) nil 0)))
    (format-time-string "%Y-%m-%d" (time-add tm 86400) t)))

(defun my/org-gantt--planned-headlines ()
  "Return ((TITLE START END STATE) ...) for planned headlines here.
START is the SCHEDULED date, or the DEADLINE when unscheduled; END
is the DEADLINE when SCHEDULED is present too, else START + 1 day
(a lone date renders as a one-day bar); STATE is \"done\" for DONE
headlines, \"todo\" otherwise.  Titles keep neither the TODO
keyword, the priority cookie, nor the tags.

Planning lines are read with raw line scanning, not the
org-element tree: a DEADLINE on its own line after SCHEDULED
parses into the headline's paragraph rather than its :deadline
property, so element lookup misses it."
  (save-excursion
    (goto-char (point-min))
    (let (result)
      (while (re-search-forward "^[ \t]*\\*+ " nil t)
        (let ((hl (org-element-at-point)))
          (when (and hl (eq (car hl) 'headline))
            (let* ((title (org-element-property :raw-value hl))
                   (kw (org-element-property :todo-keyword hl)))
              ;; :raw-value already excludes the TODO keyword; the
              ;; prefix guard keeps a heading whose text merely
              ;; starts with the keyword's letters intact.
              (when (and kw (string-prefix-p kw title))
                (setq title (substring title (1+ (length kw)))))
              (when (string-match "^\\[#.?\\] +" title)
                (setq title (substring title (match-end 0))))
              (when (org-element-property :tags hl)
                (setq title (replace-regexp-in-string "[ \t]*\\(:[^:\n]+\\)+:$" "" title)))
              (let ((sched nil) (dead nil))
                (while (and (not (eobp))
                            (progn (forward-line 1) t)
                            (looking-at "[ \t]*\\(?:SCHEDULED\\|DEADLINE\\|CLOSED\\):"))
                  (let ((line (buffer-substring-no-properties
                               (line-beginning-position) (line-end-position))))
                    (when (string-match "SCHEDULED:[ \t]*<\\([0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}\\)" line)
                      (setq sched (match-string 1 line)))
                    (when (string-match "DEADLINE:[ \t]*<\\([0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}\\)" line)
                      (setq dead (match-string 1 line)))))
                (when (or sched dead)
                  (push (list (string-trim title)
                              (or sched dead)
                              (if (and sched dead)
                                  dead
                                (my/org-gantt--day-after (or sched dead)))
                              (if (eq 'done (org-element-property :todo-type hl)) "done" "todo"))
                        result)))))))
      (nreverse result))))

(defun my/org-gantt--spec ()
  "Build a Vega-Lite Gantt spec from this buffer's planned headlines.
Returns a JSON string; raises user-error when nothing is planned.
Row order is buffer order (the spec disables Vega-Lite's y sort)."
  (let* ((rows (my/org-gantt--planned-headlines))
         (today (format-time-string "%Y-%m-%d")))
    (unless rows
      (user-error "No headlines with SCHEDULED/DEADLINE timestamps in this buffer"))
    (json-encode
     (list (cons "$schema" "https://vega.github.io/schema/vega-lite/v5.json")
           (cons "width" 640)
           (cons "data"
                 (list (cons "values"
                             (apply #'vector
                                    (mapcar (lambda (row)
                                              (list (cons "task" (nth 0 row))
                                                    (cons "start" (nth 1 row))
                                                    (cons "end" (nth 2 row))
                                                    (cons "state" (nth 3 row))))
                                            rows)))))
           (cons "layer"
                 (vector
                  ;; Durations, coloured by todo state.
                  (list (cons "mark" "bar")
                        (cons "encoding"
                              (list (cons "y" (list (cons "field" "task")
                                                    (cons "type" "nominal")
                                                    (cons "sort" nil)))
                                    (cons "x" (list (cons "field" "start")
                                                    (cons "type" "temporal")))
                                    (cons "x2" (list (cons "field" "end")
                                                     (cons "type" "temporal")))
                                    (cons "color"
                                          (list (cons "field" "state")
                                                (cons "type" "nominal")
                                                (cons "scale"
                                                      (list (cons "domain" ["todo" "done"])
                                                            (cons "range" ["#4a7ebb" "#7eb87e"]))))))))
                  ;; Today line.
                  (list (cons "mark" (list (cons "type" "rule")
                                           (cons "color" "crimson")))
                        (cons "encoding"
                              (list (cons "x" (list (cons "datum" today)
                                                    (cons "type" "temporal"))))))))))))

(defun my/org-gantt-export ()
  "Render this Org buffer's planned headlines as a Gantt chart.
Builds a Vega-Lite spec (`my/org-gantt--spec'), compiles it to SVG
with vl-convert -- the preferred format -- and displays it in
*Vega View*."
  (interactive)
  (unless (my/vega--ensure)
    (user-error "vl-convert missing -- see *vega-install* (or the message above); retry once it finishes"))
  (let* ((spec (my/org-gantt--spec))
         (json-file (make-temp-file "org-gantt-" nil ".json"))
         ;; Displayed images are re-read on every redisplay: cache dir
         ;; (not /tmp), kept and swept by `my/markdown--sweep-cache'.
         ;; The .json spec is scratch and is deleted below.
         (svg-file (make-temp-file (expand-file-name "org-gantt-"
                                                     my/markdown-cache-dir)
                                   nil ".svg")))
    (with-temp-buffer
      (insert spec)
      (write-region (point-min) (point-max) json-file nil 'silent))
    (shell-command (format "vl-convert vl2svg -i %s -o %s"
                           (shell-quote-argument json-file)
                           (shell-quote-argument svg-file)))
    (delete-file json-file)
    (let ((buf (get-buffer-create "*Vega View*")))
      (with-current-buffer buf
        (read-only-mode -1)
        (erase-buffer)
        (let ((img (create-image svg-file 'svg nil)))
          (insert-image img))
        (read-only-mode 1))
      (display-buffer buf))))

(after! org
  (map! :map org-mode-map
        :localleader
        :desc "Gantt chart from planning lines" "G" #'my/org-gantt-export))





(defun my/mermaid--expand-input (orig-fun file-name &rest args)
  "Expand FILE-NAME before passing it to ORIG-FUN (`mermaid-compile-file').
The package feeds its FILE-NAME straight to `call-process' -- no
shell -- so a `~' typed into the interactive \"f\" prompt (which
keeps it verbatim) or a relative path reaches mmdc unexpanded, and
mmdc reports \"Input file ... doesn't exist\".  `expand-file-name'
is a no-op on absolute paths; NIL (unfiled buffer) passes through
untouched."
  (apply orig-fun (if (stringp file-name) (expand-file-name file-name) file-name) args))

(after! mermaid-mode
  ;; NOTE the leading dot: `mermaid-compile-file' (C-c C-c/f/b/r in
  ;; mermaid-mode buffers) derives mmdc's -o argument by CONCATENATING
  ;; (file-name-sans-extension input) with this variable, and mmdc
  ;; rejects -o values whose extension is not md/svg/png/pdf -- a
  ;; dotless "svg" would yield "-o notesvg" -> "argument invalid".
  ;; SVG is the preferred format, so the package's own compile path
  ;; emits it too.
  (setq mermaid-output-format ".svg")

  ;; Resolve mmdc, in decreasing order of preference:
  ;; 1. `mmdc' in PATH;
  ;; 2. failing that, `mmdc' under the npm `prefix' from ~/.npmrc;
  ;; 3. failing that, Option B: Docker/Podman instead of host Node
  ;;    + Puppeteer.
  (let ((mmdc (executable-find "mmdc"))
        (npmrc (expand-file-name "~/.npmrc")))
    (unless mmdc
      (when (file-readable-p npmrc)
        (with-temp-buffer
          (insert-file-contents npmrc)
          (when (re-search-forward "^[ \t]*prefix[ \t]*=[ \t]*\\(.+?\\)[ \t]*$" nil t)
            (let ((bin (expand-file-name "bin/mmdc" (match-string 1))))
              (when (file-executable-p bin)
                (setq mmdc bin)))))))
    (cond
     ;; Options A1/A2: a native mmdc binary.
     (mmdc
      (setq mermaid-mmdc-location mmdc
            mermaid-flags ""))

     ;; Option B: Docker/Podman instead of host Node + Puppeteer
     (t
      (setq mermaid-mmdc-location "docker"
            mermaid-flags (format "run --rm -u %d:%d -v /tmp:/tmp ghcr.io/mermaid-js/mermaid-cli/mermaid-cli"
                                  (user-uid) (user-gid))))))

  ;; Expand the input path at the package's single compile choke point
  ;; (see `my/mermaid--expand-input').  Re-attached cleanly on config
  ;; reloads, mirroring the markdown-preview advice above.
  (advice-remove 'mermaid-compile-file #'my/mermaid--expand-input)
  (advice-add 'mermaid-compile-file :around #'my/mermaid--expand-input))

;; Render .svg with Emacs's native SVG support instead of ImageMagick.
;; The distro's /etc/IM-7/policy.xml makes the SVG coder write-only
;; ("...generate these formats without accepting potentially untrusted
;; input"), so an ImageMagick *read* of any .svg fails with "attempt to
;; perform an operation not authorized by the security policy 'SVG'".
;; `image-mode' forces :type imagemagick on every file whose extension
;; is absent from `imagemagick-types-inhibit' (see
;; `image--imagemagick-wanted-p'), so the mermaid .svg output -- which
;; auto-revert re-renders after every mmdc run -- kept replaying that
;; error.  Inhibiting SVG sends image-mode to the native librsvg-backed
;; renderer instead, keeping the ImageMagick policy out of the loop.
;; (Alternative: grant the SVG coder read access in policy.xml.)
(add-to-list 'imagemagick-types-inhibit 'SVG)
