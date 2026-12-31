;;; modules/config/diagrams.el -*- lexical-binding: t; -*-
;; Diagrams and charts: Mermaid/Vega extraction, mmdc and vl-convert
;; resolution, rendering, the unified SVG viewer, saving blocks to
;; .png/.svg files and opening them in the browser, the offline
;; markdown-preview interceptor, the Org-to-Gantt exporter, and the
;; mermaid-mode/json-mode/markdown-mode/org-mode keybindings.  SVG is
;; the preferred output format (preview refs, Gantt export,
;; mermaid-mode's own compile path, the viewer); PNG stays one key
;; away in the save function.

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

;; The charts' background color lives in one variable: when
;; `my/mermaid-background' is set, every mmdc call this config owns
;; passes it as mmdc's `-b' flag -- the viewers/save-as/browser
;; renderer and the offline preview filter through
;; `my/mmdc-base-command' below, mermaid-mode's own compile path
;; through the `mermaid-compile-file' advice further down.  NIL,
;; the default, appends no flag, leaving mmdc's own default in
;; effect (white as of mermaid-cli 12).

(defcustom my/mermaid-background nil
  "Background color for Mermaid charts rendered to SVG or PNG.
When non-nil the value is passed to mmdc as its `-b' flag:
\"transparent\" blends charts with the surrounding theme (the
Emacs frame in the view buffers, the page in the browser and the
offline preview), any CSS color name or hex works.  NIL -- the
default -- passes no flag, leaving mmdc's own default in effect."
  :type '(choice (const :tag "mmdc default" nil)
                 string))

(defun my/mmdc-base-command ()
  "Return the mmdc invocation prefix, honoring `mermaid-mode' settings.

Single source of truth for every mmdc call in this config: uses
`mermaid-mmdc-location' (falls back to PATH) and `mermaid-flags',
plus `my/mermaid-background' as the `-b' flag when it is set
(NIL leaves mmdc's own default in effect).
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
     (format "%s %s%s"
             ;; Conditional on a leading ~: a bare expand-file-name
             ;; would also resolve relative names ("docker", "mmdc")
             ;; against `default-directory', which is not wanted.
             (if (string-prefix-p "~" loc) (expand-file-name loc) loc)
             (and (boundp 'mermaid-flags) mermaid-flags)
             ;; `or' with an empty string, not a bare `and': `format'
             ;; prints a NIL argument as the literal "nil", which would
             ;; reach mmdc as a positional argument.
             (or (and my/mermaid-background
                      (format " -b %s" my/mermaid-background))
                  "")))))

(defun my/markdown--diagram-display (file ext buf-name)
  "Display FILE (an image of type EXT) in buffer BUF-NAME.
The presentation step both renderers share.  A displayed image is
re-read on every redisplay, so FILE must outlive the command that
created it -- the renderers' cache-dir files do (see
`my/markdown-cache-dir')."
  (let ((buf (get-buffer-create buf-name)))
    (with-current-buffer buf
      (read-only-mode -1)
      (erase-buffer)
      (insert-image (create-image file (intern ext) nil))
      (read-only-mode 1))
    (display-buffer buf)))

(defun my/markdown-mermaid-render (ext &optional save-to no-display)
  "Extract the Mermaid/Mermaid-Lite code block at point, compile to
EXT (\"png\" or \"svg\") with mmdc, and display it in *Mermaid View*.

When SAVE-TO is non-nil, the rendered image is saved there (overwriting)
in addition to being displayed; see `my/markdown-diagram-save-as'.

With NO-DISPLAY the *Mermaid View* buffer is left alone and the
image is only rendered to (and returned from) the cache dir; see
`my/markdown-diagram-open-in-browser', whose presentation IS the
browser.

Returns the path of the rendered image (the cache-dir file the
viewer displays), or NIL when there was nothing to render."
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
        ;; call-process-shell-command, not `shell-command': the
        ;; converters chatter (mmdc/puppeteer progress, vl-convert
        ;; stats) and `shell-command' pops `*Shell Command Output*'
        ;; into the window whenever that overflows the echo area.
        ;; The diagram pipeline has nothing to show from it, so the
        ;; output is discarded.  The "-ic" binding above still
        ;; applies: call-process-shell-command reads
        ;; `shell-command-switch' dynamically.
        (call-process-shell-command
         (format "export PUPPETEER_ARROW_ARGS='[\"--no-sandbox\", \"--disable-setuid-sandbox\"]'; %s -i %s -o %s"
                 (my/mmdc-base-command)
                 (shell-quote-argument mmd-file)
                 (shell-quote-argument img-file))
         nil nil))
      (delete-file mmd-file)

      ;; 3. Native Buffer Presentation -- skipped when NO-DISPLAY:
      ;; the browser front end owns no view buffer (that is
      ;; `my/markdown-diagram-view''s job), it just opens the file.
      (unless no-display
        (my/markdown--diagram-display img-file ext "*Mermaid View*"))

      ;; 4. Optional save to a file of the user's choosing (see
      ;; `my/markdown-diagram-save-as').  The cache-dir copy remains
      ;; what the viewer displays, so redisplay keeps working after
      ;; this command returns.
      (when save-to
        (copy-file img-file save-to t)
        (message "Saved Mermaid %s to %s" ext save-to))
      img-file)))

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
for this action: the unified viewer (`my/markdown-diagram-view')
raises a retryable user-error, and the offline preview leaves the
Vega blocks as source (the NEXT preview renders them)."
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

(defun my/vega--convert-subcommand (spec ext)
  "Return the vl-convert subcommand that compiles SPEC to EXT.
Plain Vega specs take the `vg' forms, Vega-Lite the `vl' forms
(see `my/vega--lite-spec-p'): \"svg\" selects `vg2svg'/`vl2svg',
\"png\" the direct `vg2png'/`vl2png' -- no svg2png round trip."
  (pcase ext
    ("png" (if (my/vega--lite-spec-p spec) "vl2png" "vg2png"))
    (_    (if (my/vega--lite-spec-p spec) "vl2svg" "vg2svg"))))

(defun my/markdown-vega-view-render (ext &optional save-to no-display)
  "Extract the Vega/Vega-Lite code block at point, compile to
EXT (\"png\" or \"svg\") with vl-convert, and display it in *Vega View*.

When SAVE-TO is non-nil, the rendered image is saved there
(overwriting) in addition to being displayed; see
`my/markdown-diagram-save-as'.

With NO-DISPLAY the *Vega View* buffer is left alone and the image
is only rendered to (and returned from) the cache dir; see
`my/markdown-diagram-open-in-browser', whose presentation IS the
browser.

Returns the path of the rendered image (the cache-dir file the
viewer displays), or NIL when there was nothing to render."
  (interactive)
  ;; 0. Binary check: proactively starts install_vega when missing.
  (unless (my/vega--ensure)
    (user-error "vl-convert missing -- see *vega-install* (or the message above); retry once it finishes"))
  (let ((vega-str nil)
        (vega-file (make-temp-file "emacs-vega-" nil ".json"))
        ;; The displayed chart is re-read on every redisplay: cache dir
        ;; (not /tmp), kept and swept by `my/markdown--sweep-cache'.
        ;; The .json spec is scratch and is deleted below.
        (out-file (make-temp-file (expand-file-name (format "emacs-vega-%s-" ext)
                                                            my/markdown-cache-dir)
                                  nil (concat "." ext))))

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

    ;; 2. The Core Compilation Pipeline: one vl-convert call writing
    ;; straight to the requested format (vl2png/vg2png for PNG -- no
    ;; svg2png round trip through a second temp file).
    (when (and vega-str (not (string-empty-p (string-trim vega-str))))
      (with-temp-buffer
        (insert vega-str)
        (write-region (point-min) (point-max) vega-file nil 'silent))

      ;; Vega-Lite specs compile through vl2png/vl2svg, plain Vega
      ;; specs through vg2png/vg2svg (see `my/vega--convert-subcommand').
      ;; Output discarded -- see the mermaid renderer's call.
      (call-process-shell-command
       (format "vl-convert %s -i %s -o %s"
               (my/vega--convert-subcommand vega-str ext)
               (shell-quote-argument vega-file)
               (shell-quote-argument out-file))
       nil nil)
      (delete-file vega-file)

      ;; 3. Native Buffer Presentation -- skipped when NO-DISPLAY:
      ;; the browser front end owns no view buffer (that is
      ;; `my/markdown-diagram-view''s job), it just opens the file.
      (unless no-display
        (my/markdown--diagram-display out-file ext "*Vega View*"))

      ;; 4. Optional save to a file of the user's choosing (see
      ;; `my/markdown-diagram-save-as').  The cache-dir copy remains
      ;; what the viewer displays, so redisplay keeps working after
      ;; this command returns.
      (when save-to
        (copy-file out-file save-to t)
        (message "Saved Vega %s to %s" ext save-to))
      out-file)))

;; --- Viewing, saving and opening embedded blocks ---
;; `my/markdown-diagram-view' is the unified viewer: it renders the
;; diagram at point as SVG -- the preferred format -- into the
;; renderers' *Mermaid View* / *Vega View* buffers, superseding the
;; former per-kind, per-format wrappers
;; `my/markdown-{mermaid,vega}-view-{png,svg}'.  The renderers above
;; grew an optional SAVE-TO argument (they copy the cache-dir render
;; there, so the displayed image keeps its cache-dir home) and a
;; NO-DISPLAY flag -- the browser front end sets it, the browser
;; being its presentation and the view buffers belonging to
;; `my/markdown-diagram-view'.  Both RETURN the cache-dir render
;; path, which `my/markdown-diagram-open-in-browser' hands to
;; `xdg-open'.
;; `my/markdown-diagram-save-as' is the persist front end: it asks
;; for the destination directory, the format and the file name, then
;; delegates.  All three share `my/markdown--diagram-kind' (block
;; detection); save-as is the only one that prompts for a format
;; (`my/markdown--diagram-format') -- the viewer and the browser
;; step never do, SVG simply being the answer.

(defun my/markdown--diagram-kind-at-point ()
  "Return `mermaid' or `vega' when point is inside such a fenced block, else NIL.
Fence parity is tracked from `point-min', so the answer is the block
that actually encloses point: the extractors' scan-up/scan-down would
otherwise let an unrelated Mermaid opening fence above an intervening
block claim the point (the mermaid extractor accepts any bare closing
fence below it; the vega one scans for its own fence first and is
immune).  ```vega and ```vega-lite both answer `vega'.  Pure regex
scanning, no fontification needed (see the viewers' jit-lock
comments)."
  (let ((orig (point))
        kind open open-lang block-start)
    (save-excursion
      ;; Mirror the extractors' end-of-line trick: a cursor anywhere
      ;; on a fence line counts as sitting on that fence, so measure
      ;; containment from the line's end, not the raw point.
      (end-of-line)
      (setq orig (point))
      (goto-char (point-min))
      (while (and (not kind)
                  (re-search-forward "^[ \t]*```\\([A-Za-z0-9_-]*\\)[ \t]*$" nil t))
        (let ((lang (match-string 1))
              (pos (point)))
          (if open
              ;; Closing fence: the open block spans BLOCK-START..POS,
              ;; inclusive of both fence lines.  ORIG is normalized to
              ;; end-of-line (see above), so `<= block-start orig'
              ;; keeps a cursor on the opening fence's own line inside
              ;; the block and `<= orig pos' a cursor on the closing
              ;; one -- the extractors' end-of-line scan likewise
              ;; claim a fence line for the block it belongs to.
              (progn
                (when (and (<= block-start orig) (<= orig pos))
                  (pcase open-lang
                    ("mermaid" (setq kind 'mermaid))
                    ((or "vega" "vega-lite") (setq kind 'vega))))
                ;; Open resets even when the block does not enclose
                ;; point -- parity for the fences below must survive.
                (setq open nil))
            ;; Opening fence.
            (setq open t
                  open-lang (downcase lang)
                  block-start pos)))))
    kind))

(defun my/markdown--diagram-kind ()
  "Return `mermaid' or `vega' for the diagram at point, else signal.
mermaid-mode and json-mode buffers are wholly that diagram; in
markdown buffers the fence enclosing point decides (see
`my/markdown--diagram-kind-at-point').  Signals user-error when
point belongs to neither."
  (let ((kind (cond
               ((derived-mode-p 'mermaid-mode) 'mermaid)
               ((derived-mode-p 'json-mode) 'vega)
               ((derived-mode-p 'markdown-mode) (my/markdown--diagram-kind-at-point))
               (t nil))))
    (unless kind
      (user-error "Point is not inside a Mermaid or Vega block"))
    kind))

(defun my/markdown--diagram-format ()
  "Prompt for a diagram format: \"svg\" (the preferred one) or \"png\"."
  (completing-read "Diagram format: " '("svg" "png") nil t nil nil "svg"))

(defun my/markdown-diagram-view ()
  "Render the Mermaid/Vega diagram at point as SVG and display it.
The unified viewer, superseding `my/markdown-mermaid-view-png',
`my/markdown-mermaid-view-svg', `my/markdown-vega-view-png' and
`my/markdown-vega-view-svg'.  Block detection matches
`my/markdown-diagram-save-as': embedded blocks in markdown buffers,
whole mermaid-mode / json-mode buffers.  The image lands in the
renderers' *Mermaid View* / *Vega View* buffer, as SVG (the
preferred format).  PNG needs no viewer command of its own:
`my/markdown-diagram-save-as' writes it to a file, and the mind-map
preview (modules/config/obsidian.el) keeps its PNG preview by
calling `my/markdown-mermaid-render' directly."
  (interactive)
  (pcase (my/markdown--diagram-kind)
    ('mermaid (my/markdown-mermaid-render "svg"))
    ('vega   (my/markdown-vega-view-render "svg"))))

(defun my/markdown-diagram-save-as ()
  "Save the Mermaid/Vega diagram at point as an image file.
Prompts for the destination directory, the format (\"svg\" -- the
preferred one -- or \"png\") and the file name (pre-filled from the
buffer's base name), then delegates to the matching renderer
(`my/markdown-mermaid-render' / `my/markdown-vega-view-render'),
which writes the image there -- the echo area reports the absolute
path -- and displays it as usual.  Like the viewers, this works on
embedded blocks in markdown buffers and on whole mermaid-mode /
json-mode buffers."
  (interactive)
  (let ((kind (my/markdown--diagram-kind)))
    (let* ((dir (read-directory-name (format "Save %s diagram in: "
                                             (capitalize (symbol-name kind)))
                                     nil nil nil))
           (ext (my/markdown--diagram-format))
           (base (file-name-sans-extension (or (buffer-file-name) "diagram")))
           (name (read-file-name (format "Save %s diagram as: "
                                         (capitalize (symbol-name kind)))
                                 dir
                                 (format "%s-%s.%s" base kind ext)
                                 nil)))
      (cond
       ((string-empty-p dir)
        (user-error "No directory given -- nothing saved"))
       ((string-empty-p name)
        (user-error "No file name given -- nothing saved"))
       (t
        (let ((file (expand-file-name name dir)))
          (pcase kind
            ('mermaid (my/markdown-mermaid-render ext file))
            ('vega (my/markdown-vega-view-render ext file)))))))))

(defun my/markdown-diagram-open-in-browser ()
  "Render the Mermaid/Vega diagram at point as SVG and open it in the browser.
Renders the image to the cache dir exactly like the viewers do --
SVG, the preferred format, no format prompt -- with NO-DISPLAY set
so no view buffer is touched (that is
`my/markdown-diagram-view''s job), then hands the file to
`xdg-open', which routes it to the mime-default application, a
browser for SVG.  Block detection matches
`my/markdown-diagram-save-as': embedded blocks in markdown buffers,
whole mermaid-mode / json-mode buffers.  PNG goes through
`my/markdown-diagram-save-as' instead."
  (interactive)
  (let* ((kind (my/markdown--diagram-kind))
         ;; No save-to and no view buffer (NIL T): the browser is
         ;; the presentation -- see `my/markdown-diagram-view'.
         (out (if (eq kind 'mermaid)
                  (my/markdown-mermaid-render "svg" nil t)
                (my/markdown-vega-view-render "svg" nil t))))
    (unless (and out (file-exists-p out))
      (user-error "Nothing rendered -- no image file produced"))
    ;; start-process, not `shell-command': a single argument needs
    ;; no shell, and the fire-and-forget browser launch leaves no
    ;; `*Shell Command Output*' buffer (nor an echo-area echo of
    ;; xdg-open's chatter) behind.
    (start-process "xdg-open" nil "xdg-open" out)
    (message "Opened %s diagram in the browser: %s" kind out)))

;; `v' is the unified SVG viewer and `B' (free in both maps --
;; markdown's `o' is `markdown-open') opens the SVG in the browser;
;; both auto-detect the block kind, so the old per-kind/per-format
;; keys (V, d, D) are gone.  PNG is one `S' away.
(after! json-mode
  (map! :map json-mode-map
        :localleader
        :desc "View Vega Chart (SVG)" "v" #'my/markdown-diagram-view
        :desc "Save Vega Chart As File" "S" #'my/markdown-diagram-save-as
        :desc "Open Vega Chart In Browser" "B" #'my/markdown-diagram-open-in-browser))

(after! markdown-mode
  (map! :map markdown-mode-map
        :localleader
        :desc "View Embedded Diagram (SVG)" "v" #'my/markdown-diagram-view
        :desc "Save Embedded Diagram As File" "S" #'my/markdown-diagram-save-as
        :desc "Open Embedded Diagram In Browser" "B" #'my/markdown-diagram-open-in-browser))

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
              ;; Output discarded -- see the mermaid renderer's call.
              (call-process-shell-command
               (format "vl-convert %s -i %s -o %s"
                       (my/vega--convert-subcommand vega-code "svg")
                       (shell-quote-argument json-file)
                       (shell-quote-argument svg-file))
               nil nil)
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

        ;; Execute the local mermaid-cli binary pipeline tool natively.
        ;; The background color comes from `my/mermaid-background' via
        ;; `my/mmdc-base-command' -- "transparent" is what blends the
        ;; chart with the browser theme modes; NIL leaves mmdc's own
        ;; default in effect.
        ;; Output discarded -- see the mermaid renderer's call.
        (call-process-shell-command
         (format "%s -i %s -o %s"
                 (my/mmdc-base-command)
                 (shell-quote-argument tmp-mmd-file)
                 (shell-quote-argument svg-file))
         nil nil)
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
    ;; Output discarded -- see the mermaid renderer's call.
    (call-process-shell-command
     (format "vl-convert vl2svg -i %s -o %s"
             (shell-quote-argument json-file)
             (shell-quote-argument svg-file))
     nil nil)
    (delete-file json-file)
    (my/markdown--diagram-display svg-file "svg" "*Vega View*")))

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
untouched.

The same advice also feeds `my/mermaid-background' to the
package's compile path: mmdc's argv there is built from
`mermaid-flags' and nothing else, so the `-b' flag is injected by
extending that variable for the duration of the call (dynamic
binding -- a defcustom, so `let' applies).  With the background
variable NIL the flags come out unchanged and mmdc keeps its own
default."
  (let ((mermaid-flags
         (string-trim
          (format "%s %s"
                  mermaid-flags
                  ;; `or' with an empty string: `format' would print a
                  ;; NIL argument as the literal "nil" (see the same
                  ;; guard in `my/mmdc-base-command').
                  (or (and my/mermaid-background
                           (format "-b %s" my/mermaid-background))
                      "")))))
    (apply orig-fun (if (stringp file-name) (expand-file-name file-name) file-name) args)))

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

  ;; Expand the input path AND inject `my/mermaid-background' as
  ;; mmdc's -b flag at the package's single compile choke point (both
  ;; duties live in `my/mermaid--expand-input').  Re-attached cleanly
  ;; on config reloads, mirroring the markdown-preview advice above.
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
