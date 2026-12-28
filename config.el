;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-

;; --- Identity ---
;; --- Identity (Dynamic from Git) ---
(setq user-full-name
      (shell-command-to-string "git config --get user.name | tr -d '\\n'"))

(setq user-mail-address
      (shell-command-to-string "git config --get user.email | tr -d '\\n'"))

;; --- UI & Fonts ---
(setq doom-theme 'doom-one)
(setq display-line-numbers-type t)

;; Standards for Plasma 6 (Using Nerd Fonts)
;; Ensure you've run M-x nerd-icons-install-fonts
(after! unicode-fonts
  (unicode-fonts-setup))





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
  (let ((loc (if (and (boundp 'mermaid-mmdc-location) mermaid-mmdc-location)
                 mermaid-mmdc-location
               "mmdc")))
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
        (img-file (make-temp-file "emacs-mermaid-" nil (concat "." ext)))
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
      (delete-file img-file))))

(defun my/markdown-mermaid-view-png ()
  "Extract the Mermaid/Mermaid-Lite code block at point, compile to PNG, and display it."
  (interactive)
  (my/markdown-mermaid-render "png"))

(defun my/markdown-mermaid-view-svg ()
  "Extract the Mermaid/Mermaid-Lite code block at point, compile to SVG, and display it."
  (interactive)
  (my/markdown-mermaid-render "svg"))

(defun my/markdown-vega-view-png ()
  "Extract the Vega/Vega-Lite code block at point, compile to PNG, and display it."
  (interactive)
  (let ((vega-str nil)
        (vega-file (make-temp-file "emacs-vega-" nil ".json"))
        (png-file  (make-temp-file "emacs-vega-" nil ".png"))
        (svg-file  (make-temp-file "emacs-vega-" nil ".svg")))
    
    ;; 1. Context Detection
    (cond
     ;; Scenario A: Inside a Markdown buffer (Using outsourced clean function)
     ((derived-mode-p 'markdown-mode)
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

      (shell-command (format "vl2svg %s %s" 
                             (shell-quote-argument vega-file) 
                             (shell-quote-argument svg-file)))
      (delete-file vega-file)

      (shell-command (format "resvg-cli %s %s" 
                             (shell-quote-argument svg-file) 
                             (shell-quote-argument png-file)))
      (delete-file svg-file)
      
      ;; 3. Native Buffer Presentation
      (let ((buf (get-buffer-create "*Vega View*")))
        (with-current-buffer buf
          (read-only-mode -1)
          (erase-buffer)
          (let ((img (create-image png-file 'png nil)))
            (insert-image img))
          (read-only-mode 1))
        (display-buffer buf))
      (delete-file png-file))))

(after! json-mode
  (map! :map json-mode-map
        :localleader
        :desc "View Vega Chart (PNG)" "v" #'my/markdown-vega-view-png))

(after! markdown-mode
  (map! :map markdown-mode-map
        :localleader
        :desc "View Embedded Vega (PNG)"    "v" #'my/markdown-vega-view-png
        :desc "View Embedded Mermaid (PNG)" "d" #'my/markdown-mermaid-view-png))

(defvar my/markdown-local-tmp-files nil
  "Tracks all local temporary PNG files generated during offline markdown previews.")

(defun my/markdown-filter-compile-embedded-blocks (string)
  "Processor that transforms both Vega and Mermaid code blocks into inline PNG references."
  (let ((processed-str string)
        (start-pos 0))
    
    ;; ==========================================
    ;; LOOP 1: Process Vega & Vega-Lite Blocks
    ;; ==========================================
    (while (string-match "^\\([ \t]*\\)```\\(?:vega-lite\\|vega\\)\n\\(\\(?:.\\|\n\\)*?\\)```" processed-str start-pos)
      (let* ((indent (match-string 1 processed-str))
             (vega-code (match-string 2 processed-str))
             (svg-file (make-temp-file "emacs-vega-local-" nil ".svg"))
             (png-file (make-temp-file "emacs-vega-local-" nil ".png"))
             (replacement-link ""))
        
        (push png-file my/markdown-local-tmp-files)
        
        ;; Compile Vega JSON to SVG
        (with-temp-buffer
          (insert vega-code)
          (shell-command-on-region (point-min) (point-max) "vl2svg" nil t)
          (write-region (point-min) (point-max) svg-file nil 'silent))
        
        ;; Render SVG to high-res PNG
        (shell-command (format "resvg-cli %s %s" 
                               (shell-quote-argument svg-file) 
                               (shell-quote-argument png-file)))
        (delete-file svg-file)
        
        (setq replacement-link (format "\n%s![Vega Chart](file://%s)\n" indent png-file))
        (setq processed-str (replace-match replacement-link t t processed-str))
        (setq start-pos (+ (match-beginning 0) (length replacement-link)))))

    ;; Reset cursor position for the second parsing engine sweep
    (setq start-pos 0)

    ;; ==========================================
    ;; LOOP 2: Process Mermaid Syntax Blocks
    ;; ==========================================
    (while (string-match "^\\([ \t]*\\)```mermaid\n\\(\\(?:.\\|\n\\)*?\\)
```" processed-str start-pos)
      (let* ((indent (match-string 1 processed-str))
             (mermaid-code (match-string 2 processed-str))
             (tmp-mmd-file (make-temp-file "emacs-mermaid-local-" nil ".mmd"))
             (png-file (make-temp-file "emacs-mermaid-local-" nil ".png"))
             (replacement-link ""))
        
        (push png-file my/markdown-local-tmp-files)
        
        ;; Save raw text block context to a temporary definition layout file
        (with-temp-buffer
          (insert mermaid-code)
          (write-region (point-min) (point-max) tmp-mmd-file nil 'silent))
        
        ;; Execute the local mermaid-cli binary pipeline tool natively
        ;; Note: We set background transparent (-b transparent) to cleanly blend with browser theme modes
        (shell-command (format "%s -i %s -o %s -b transparent" 
                               (my/mmdc-base-command)
                               (shell-quote-argument tmp-mmd-file) 
                               (shell-quote-argument png-file)))
        (delete-file tmp-mmd-file)
        
        (setq replacement-link (format "\n%s![Mermaid Chart](file://%s)\n" indent png-file))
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





(after! mermaid-mode
  ;; NOTE the leading dot: `mermaid-compile-file' (C-c C-c/f/b/r in
  ;; mermaid-mode buffers) derives mmdc's -o argument by CONCATENATING
  ;; (file-name-sans-extension input) with this variable, and mmdc
  ;; rejects -o values whose extension is not md/svg/png/pdf -- a
  ;; dotless "png" would yield "-o notepng" -> "argument invalid".
  ;; Or use ".svg" if preferred.
  (setq mermaid-output-format ".png")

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
                                  (user-uid) (user-gid)))))))

































;; --- Obsidian Vault ---
;; obsidian.el: Emacs front-end for the Obsidian vault (vault cache of
;; links/backlinks/tags, capture, wiki-link navigation, tag search).
;; xeft: Xapian-backed full-text search — for query-first workflows where
;; you don't know in advance what you'll be looking for.

(setq markdown-enable-wiki-links t)

(defcustom my/obsidian-index-directory "_indexes"
  "Vault subdirectory where generated index notes are written.

Used by `my/obsidian-index-from-query'. Excluded from the
obsidian.el vault cache and from xeft indexing via
`obsidian-excluded-directories'."
  :type 'string)

(defun my/obsidian-index-slug (text)
  "Return TEXT as a filename-safe slug: lowercase, dashes, trimmed."
  (let ((slug (replace-regexp-in-string "[^a-z0-9]+" "-" (downcase text))))
    (if (string-empty-p (string-trim slug "-"))
        "index"
      (string-trim slug "-"))))

(defun my/obsidian-first-content-line (content)
  "Return the first non-empty line of CONTENT, trimmed."
  (car (member-if (lambda (line) (not (string-empty-p (string-trim line))))
                  (split-string content "\n"))))

(defun my/obsidian-index-from-query (query &optional snippets)
  "Build a markdown index note from QUERY over the Obsidian vault.

QUERY is a `#tag' (indexes every note carrying that tag) or a
regular expression matched against note contents (smart case, like
`rg': case-insensitive unless QUERY contains uppercase letters).
Matching notes
are written as vault-relative wiki-links, sorted by path, into
`my/obsidian-index-directory'/<slug>.md inside the vault —
overwritten on re-run, so each query keeps one stable index note.

With prefix argument SNIPPETS, append the first matching line
(regex queries) or first content line (tag queries) of each note.
Refreshes obsidian.el's vault cache afterwards."
  (interactive "sIndex query (regexp or #tag): \nP")
  (require 'obsidian)
  (let* ((vault (file-truename obsidian-directory))
         (tagged-p (string-prefix-p "#" query))
         (tag (when tagged-p (string-remove-prefix "#" query)))
         (index-dir (expand-file-name my/obsidian-index-directory vault))
         (index-file (expand-file-name
                      (concat (my/obsidian-index-slug (or tag query)) ".md")
                      index-dir))
         (matches nil))
    (unless (file-directory-p index-dir)
      (make-directory index-dir t))
    (dolist (file (sort (directory-files-recursively vault "\\.md\\'")
                        #'string<))
      (when (obsidian-file-p file)
        (with-temp-buffer
          (insert-file-contents file)
          (let* ((content (buffer-string))
                 (tag-hit (and tagged-p
                               (seq-find (lambda (t)
                                           (string-equal-ignore-case
                                            (string-remove-prefix "#" t) tag))
                                         (obsidian-find-tags-in-string content))))
                 (line-hit (unless (or tagged-p tag-hit)
                             (let ((case-fold-search
                                    (not (string-match-p "[A-Z]" query))))
                               (save-excursion
                                 (goto-char (point-min))
                                 (and (re-search-forward query nil t)
                                      (buffer-substring-no-properties
                                       (line-beginning-position)
                                       (line-end-position))))))))
            (when (or tag-hit line-hit)
              (push (list (file-relative-name file vault)
                          (when snippets
                            (truncate-string-to-width
                             (string-trim (or line-hit
                                              (my/obsidian-first-content-line content)))
                             120)))
                    matches))))))
    (setq matches (nreverse matches))
    (with-temp-buffer
      (insert "---\ntags:\n- index\n---\n\n")
      (insert (format "# Index: `%s`\n\n" query))
      (insert (format "_Generated %s by `my/obsidian-index-from-query` — %d note(s) matched._\n\n"
                      (format-time-string "%Y-%m-%d %H:%M")
                      (length matches)))
      (dolist (m matches)
        (insert (format "- [[%s]]" (file-name-sans-extension (car m))))
        (when-let ((snippet (cadr m)))
          (unless (string-empty-p snippet)
            (insert (format " — %s" snippet))))
        (insert "\n"))
      (write-region (point-min) (point-max) index-file nil 'silent))
    (when (fboundp 'obsidian-update)
      (obsidian-update))
    (message "Obsidian index written: %s (%d notes)" index-file (length matches))
    (find-file index-file)
    index-file))

;;; Mind maps from notes (Mermaid) ------------------------------------------
;; The org-mind-map/Graphviz experiment is retired: mind maps now live
;; inside the notes themselves as Mermaid `mindmap' blocks -- plain-text
;; artifacts the Obsidian app renders natively and Emacs renders through
;; the same mmdc pipeline as any other Mermaid block (C-c l d).
;;
;; Mermaid's mindmap grammar treats ASCII ()[]{} as shape delimiters
;; (`Foo (bar)' would render as a node labelled only "bar") and decodes
;; HTML entities before parsing, so labels are escaped to their fullwidth
;; lookalikes, which pass through verbatim.  `#', `|', `:', `\"' and `%'
;; are safe inside labels (`*text*' even renders as emphasis).

(defun my/obsidian-mindmap-escape (text)
  "Escape TEXT for use as a Mermaid mindmap node label.
ASCII parentheses, brackets and braces are shape delimiters in the
mindmap grammar, so they become fullwidth lookalikes; everything
else passes through untouched."
  (setq text (string-replace "(" "（" text))
  (setq text (string-replace ")" "）" text))
  (setq text (string-replace "[" "［" text))
  (setq text (string-replace "]" "］" text))
  (setq text (string-replace "{" "｛" text))
  (setq text (string-replace "}" "｝" text))
  text)

(defun my/obsidian-mindmap-label (text)
  "Clean raw heading or wiki-link TEXT into a mindmap label.
Unwraps wiki-links (keeping display aliases), strips emphasis
markup, and collapses whitespace."
  (let ((s text)
        (out nil))
    ;; Unwrap wiki-links with a plain match loop instead of
    ;; `replace-regexp-in-string' plus a function: in Emacs 31 rris
    ;; is a C subr whose function-replacement path is fragile -- the
    ;; replacement function clobbers the match data the subr still
    ;; relies on, and returning nil signals `wrong-type-argument'.
    ;; Also note: in Emacs regexp a bare "|" is a literal pipe,
    ;; while "\|" is the alternation operator (its empty branch
    ;; matches everywhere, splitting strings into characters).
    (while (string-match "!?\\[\\[[^]\n]*\\]\\]" s)
      (let ((b (match-beginning 0))
            (e (match-end 0))
            (link (match-string 0 s)))
        (push (substring s 0 b) out)
        (when (string-prefix-p "!" link)
          (setq link (substring link 1)))
        (setq link (substring link 2 -2))
        (setq link (if (string-match-p "|" link)
                       ;; Display alias wins: [[Note|Alias]] -> Alias.
                       (car (last (split-string link "|")))
                     ;; Otherwise keep the target basename.
                     (file-name-sans-extension
                      (file-name-nondirectory
                       (car (split-string link "#"))))))
        (push link out)
        (setq s (substring s e))))
    (push s out)
    (setq s (apply #'concat (nreverse out)))
    (dolist (pair '(("**" . "") ("__" . "") ("*" . "") ("`" . "")))
      (setq s (replace-regexp-in-string (regexp-quote (car pair))
                                        (cdr pair) s)))
    (string-trim (replace-regexp-in-string "[ \t]+" " " s))))

(defun my/obsidian-mindmap-headings (&optional include-links)
  "Return mindmap entries for the current buffer, as (DEPTH . LABEL) pairs.
DEPTH is the heading level (1 = `#'), in document order.  Headings
are scanned fence-aware, so `#' lines inside code blocks are ignored,
and wiki-link markup inside heading text is unwrapped by
`my/obsidian-mindmap-label'.

With INCLUDE-LINKS non-nil, the wiki-link targets found inside each
heading's section are appended as leaves one level deeper than their
heading (deduplicated per section, document order)."
  (let ((headings nil)
        (in-fence nil))
    (save-excursion
      (goto-char (point-min))
      (while (not (eobp))
        (let ((line (buffer-substring-no-properties
                     (line-beginning-position) (line-end-position))))
          (cond
           ((string-match-p "\\`\\s-*\\(?:```\\|~~~\\)" line)
            (setq in-fence (not in-fence)))
           ((not in-fence)
            (when (string-match "\\`\\(#+\\)[ \t]+\\(.*?\\)[ \t]*\\'" line)
              ;; Two-argument `match-string' (positions are relative to
              ;; LINE, the string just matched -- the one-argument form
              ;; would read the current buffer instead).
              (let ((level (length (match-string 1 line)))
                    (label (my/obsidian-mindmap-label
                            (replace-regexp-in-string
                             "[ \t]*#+\\'" "" (match-string 2 line)))))
                (unless (string-empty-p label)
                  (push (list level label (line-end-position))
                        headings)))))))
        (forward-line 1)))
    (setq headings (nreverse headings))
    (if (not include-links)
        (mapcar (lambda (h) (cons (nth 0 h) (nth 1 h))) headings)
      (let ((entries nil))
        (dotimes (i (length headings))
          (let* ((h (nth i headings))
                 (level (nth 0 h))
                 (start (nth 2 h))
                 ;; A section runs until the next heading of the same or
                 ;; a higher level (or the end of the buffer).
                 (end (let ((next (car (member-if
                                        (lambda (n) (<= (nth 0 n) level))
                                        (nthcdr (1+ i) headings)))))
                        (if next (nth 2 next) (point-max))))
                 (seen nil))
            (push (cons level (nth 1 h)) entries)
            (let ((section (buffer-substring-no-properties start end)))
              (with-temp-buffer
                (insert section)
                (goto-char (point-min))
                (while (re-search-forward
                        "!?\\[\\[\\([^]\n]*\\)\\]\\]" nil t)
                  (let ((label (my/obsidian-mindmap-label (match-string 0))))
                    (unless (or (string-empty-p label)
                                (member label seen))
                      (push (cons (1+ level) label) entries)
                      (push label seen))))))))
        (nreverse entries)))))

(defun my/obsidian-mindmap-from-note (&optional include-links)
  "Insert a Mermaid mindmap of the current note's outline at point.
The root node is the note's title (its file name) and each heading
level becomes one indentation level, so the map mirrors the outline.
With prefix arg INCLUDE-LINKS, wiki-link targets found inside each
heading's section are appended as leaves one level deeper.

The map is inserted as a ```mermaid code block at point and rendered
immediately: the Obsidian app renders the same block natively, and
C-c l d re-renders it in Emacs at any time.  Save the buffer to keep
the map.  In vault notes the binding is C-c l m."
  (interactive "P")
  (unless (derived-mode-p 'markdown-mode)
    (user-error "Mind maps are built from markdown headings"))
  (let* ((title (let ((file (buffer-file-name)))
                  (if file
                      (file-name-sans-extension
                       (file-name-nondirectory file))
                    "Mindmap")))
         (entries (my/obsidian-mindmap-headings include-links)))
    (unless entries
      (user-error "Note has no headings to map"))
    (let ((lines (list (format "  root((%s))"
                               (my/obsidian-mindmap-escape title)))))
      (dolist (entry entries)
        (push (format "%s%s"
                      (make-string (* 2 (1+ (car entry))) ?\s)
                      (my/obsidian-mindmap-escape (cdr entry)))
              lines))
      (let ((body (concat "mindmap\n"
                          (mapconcat #'identity (nreverse lines) "\n")))
            (start (point)))
        (insert (format "\n```mermaid\n%s\n```\n" body))
        ;; Leave point inside the new block so C-c l d re-renders it.
        (goto-char start)
        (search-forward "```mermaid")
        (forward-line 1)
        (message "Mindmap inserted: %d nodes (C-c l d re-renders)"
                 (length entries))
        (my/markdown-mermaid-view-png)))))

(use-package! obsidian
  :config
  (setopt obsidian-directory (file-truename "~/Documents/Obsidian")
          obsidian-inbox-directory "Inbox")
  ;; Keep generated index notes out of the vault cache, searches and jumps
  (setq obsidian-excluded-directories
        (list (expand-file-name my/obsidian-index-directory obsidian-directory)))
  (global-obsidian-mode 1)
  ;; NOTE: obsidian-backlinks-mode is deliberately NOT enabled eagerly:
  ;; its body opens the *backlinks* side window on activation, which
  ;; split every startup session next to *scratch* even when nothing
  ;; obsidian-related had been requested.  C-c l B
  ;; (obsidian-toggle-backlinks-panel) enables the mode -- and its
  ;; live-update hook -- on first use instead.
  (map! :map obsidian-mode-map
        :localleader
        :desc "New note"         "n" #'obsidian-capture
        :desc "Daily note"       "N" #'obsidian-daily-note
        :desc "Insert link"      "l" #'obsidian-insert-link
        :desc "Insert wikilink"  "L" #'obsidian-insert-wikilink
        :desc "Follow link"      "o" #'obsidian-follow-link-at-point
        :desc "Jump to note"     "j" #'obsidian-jump
        :desc "Backlink jump"    "b" #'obsidian-backlink-jump
        :desc "Toggle backlinks" "B" #'obsidian-toggle-backlinks-panel
        :desc "Search vault"     "s" #'obsidian-search
        :desc "Find by tag"      "f" #'obsidian-find-tag
        :desc "Obsidian hydra"   "h" #'obsidian-hydra/body
        :desc "Build index note" "x" #'my/obsidian-index-from-query
        :desc "Mindmap from note" "m" #'my/obsidian-mindmap-from-note
        :desc "Xeft full-text"   "g" #'xeft))

;; Bootstrap: load obsidian.el the first time a markdown buffer opens, so
;; vault wiki-links, backlinks and the localleader menu (C-c l in this
;; non-evil fork; see doom's +emacs-bindings.el) work out of the box.
;; `global-obsidian-mode' is idempotent and only activates in vault files.
(add-hook 'markdown-mode-hook #'global-obsidian-mode)

(use-package! xeft
  :commands xeft
  :config
  ;; `obsidian-directory' and the filter/title functions below are defined
  ;; in obsidian.el, which is otherwise loaded lazily
  (require 'obsidian)
  ;; xeft declares `xeft-compile-args' as `(list string)' -- a cons widget
  ;; matching exactly one string -- but `xeft--compile-module' passes it to
  ;; make as separate arguments (and make does NOT split one argv on
  ;; spaces). Widen the type so `setopt' accepts the real value.
  (put 'xeft-compile-args 'custom-type '(repeat string))
  (setopt xeft-directory obsidian-directory
          xeft-database (expand-file-name "~/.cache/xeft/obsidian-db")
          xeft-recursive t
          ;; obsidian-file-p honors obsidian-excluded-directories, so the
          ;; _indexes directory stays out of the search index too
          xeft-file-filter #'obsidian-file-p
          xeft-title-function #'obsidian-file-title-function
          ;; Locally compiled xapian-lite flags (openSUSE layout: headers in
          ;; /usr/include, libs in /usr/lib64). Lets `xeft--compile-module'
          ;; rebuild the .so without prompting, e.g. after `doom sync'
          ;; recreates straight's build dir.
          xeft-compile-args (list "CXXFLAGS=-fPIC -I/usr/include -std=c++17"
                                  "LDFLAGS=-L/usr/lib64"
                                  "LDLIBS=-lxapian")))

;; --- Ripgrep (rg) Configuration ---
;; Optimized for mass find/replace and code navigation
(after! rg
  (setq rg-command-line-flags '("--hidden" "--glob" "!.git/*"))
  (setq rg-group-result t
        rg-show-columns t
        rg-ignore-case 'smart)
  ;; Automatically save all buffers after a mass wgrep change
  (setq wgrep-auto-save-buffer t))

;; --- Language Specifics ---
;; Java 11 symlink for Scala/Metals compatibility (openSUSE path)
(after! scala
  (setq lsp-metals-java-home "~/tools/jdk-11"))

;; AI Integration (Claude/Aider)
(after! claude-code-ide
  (setq claude-code-ide-model "claude-3-5-sonnet-latest"))

;; --- Org (Obsidian) ---
(setq org-directory "~/Documents/org/")

;; Agenda Logic: only active TODO sources, kept lean for performance
(setq org-agenda-files
      (list (expand-file-name "todo.org" org-directory)
            (expand-file-name "gtd/inbox.org" org-directory)
            (expand-file-name "gtd/kanban.org" org-directory)))

;; --- Projectile Configuration ---
(after! projectile
  (setq projectile-project-search-path '("~/projects" "~/dotfiles"))
  ;; Hybrid indexing is faster on Linux/openSUSE
  (setq projectile-indexing-method 'hybrid))

;; --- Module & Secret Loading ---
(when (file-exists-p! "secret.el" doom-user-dir)
  (load! "secret"))

;; Modularizing configs for better Dotfile maintenance
(load! "modules/contacts/config")
(load! "modules/calendar/config")
(load! "modules/kanban/config")
(load! "modules/hydra/config")

;; --- Custom File Redirection ---
;; Keeps this config.el clean from GUI-generated noise
(setq custom-file (expand-file-name "custom.el" doom-user-dir))
(when (file-exists-p custom-file)
  (load custom-file))

;; --- Keybindings ---
(map! :leader
      (:prefix ("s" . "search")
       :desc "Ripgrep Menu"   "R" #'rg-menu))
