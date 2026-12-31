;;; modules/config/obsidian.el -*- lexical-binding: t; -*-
;; Obsidian vault integration: obsidian.el/xeft setup, the index-note
;; builder and the Mermaid mindmap generator (plus the markdown-mode
;; bootstrap hook).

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
                               ;; obsidian-find-tags-in-string already
                               ;; strips the leading "#".
                               (seq-find (lambda (found-tag)
                                           (string-equal-ignore-case found-tag tag))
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
;; Mind maps live inside the notes themselves as Mermaid `mindmap'
;; blocks -- plain-text artifacts the Obsidian app renders natively and
;; Emacs renders through the same mmdc pipeline as any other Mermaid
;; block (C-c l v).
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
C-c l v re-renders it in Emacs at any time.  Save the buffer to keep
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
        ;; Leave point inside the new block so C-c l v re-renders it.
        (goto-char start)
        (search-forward "```mermaid")
        (forward-line 1)
        (message "Mindmap inserted: %d nodes (C-c l v re-renders)"
                 (length entries))
        ;; PNG preview on purpose: mind maps display best rasterized,
        ;; and the renderers stay the workhorse behind every viewer.
        (my/markdown-mermaid-render "png")))))

(use-package! obsidian
  ;; Deferred on purpose: `:after-call' is a deferring keyword (use-package
  ;; appends `:defer' automatically), so obsidian.el -- and everything its
  ;; load drags along -- stays out of startup: no vault-cache rescan, no
  ;; update-timer chatter, no "Setting obsidian-directory" message from the
  ;; defcustom expanding against the launch cwd.  The first markdown-mode
  ;; activation pulls the package in through a self-removing hook that then
  ;; runs the :config below (eval-after-load), so the vault setopts,
  ;; global-obsidian-mode and the localleader bindings land on the first
  ;; markdown buffer -- that very buffer included, since the hook fires as
  ;; part of its markdown-mode activation.  A `:commands'-only deferral
  ;; would leave that first vault note without obsidian-mode and its keys.
  ;; The autoloaded entry points (obsidian-capture, obsidian-jump, ...)
  ;; load the feature on first call, bootstrapping :config the same way.
  :after-call markdown-mode-hook
  :config
  ;; Guard the vault dir: the package setter signals user-error on a
  ;; missing directory, which would abort the rest of :config on a
  ;; fresh install (bootstrap.sh never creates the vault).
  (let ((vault (file-truename "~/Documents/Obsidian")))
    (unless (file-directory-p vault) (make-directory vault t))
    (setopt obsidian-directory vault
            obsidian-inbox-directory "Inbox"))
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
        :desc "Obsidian hydra"   "h" #'my/obsidian-hydra/body
        :desc "Build index note" "x" #'my/obsidian-index-from-query
        :desc "Mindmap from note" "m" #'my/obsidian-mindmap-from-note
        :desc "Xeft full-text"   "g" #'xeft))

(use-package! xeft
  :commands xeft
  :config
  ;; `obsidian-directory' and the filter/title functions below are
  ;; defined in obsidian.el, which is now deferred: it loads on the
  ;; first markdown-mode buffer (see the :after-call above).  `M-x
  ;; xeft' can beat that, so this require is the cheap insurance that
  ;; the package is present when xeft's :config runs.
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
