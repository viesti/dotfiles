;;; km-markdown-view.el --- Reading view for markdown -*- lexical-binding: t; -*-

;;; Commentary:
;; Read-only markdown view with hidden markup, olivetti, mixed-pitch
;; and tables rendered via overlays.  Toggle with C-c v.

;;; Code:

(use-package olivetti
  :ensure t
  :custom (olivetti-body-width 90))

(use-package mixed-pitch
  :ensure t)

;;;; Tables

(defvar km/markdown-table-width 88
  "Maximum width of a rendered table, in characters.")

(defun km/markdown--clean-cell (s)
  (thread-last s
    (replace-regexp-in-string "!?\\[\\([^]]*\\)\\]([^)]*)" "\\1")
    (replace-regexp-in-string "\\*\\*\\([^*]+\\)\\*\\*" "\\1")
    (replace-regexp-in-string "`\\([^`]*\\)`" "\\1")))

(defun km/markdown--table-cells (line)
  (mapcar #'km/markdown--clean-cell
          (split-string (string-trim line "[ \t]*|?[ \t]*" "[ \t]*|?[ \t]*")
                        "[ \t]*|[ \t]*")))

(defun km/markdown--fit-widths (widths budget)
  "Shrink the widest columns of WIDTHS until their sum fits BUDGET."
  (let ((ws (copy-sequence widths)))
    (while (and (> (apply #'+ ws) budget)
                (> (apply #'max ws) 12))
      (let ((i (seq-position ws (apply #'max ws))))
        (setf (nth i ws) (1- (nth i ws)))))
    ws))

(defun km/markdown--wrap (s width)
  (if (<= (string-width s) width)
      (list s)
    (with-temp-buffer
      (insert s)
      (let ((fill-column width))
        (fill-region (point-min) (point-max)))
      (split-string (buffer-string) "\n"))))

(defun km/markdown--pad (s width)
  (concat s (make-string (max 0 (- width (string-width s))) ?\s)))

(defun km/markdown--render-row (cells widths)
  (let* ((wrapped (seq-mapn #'km/markdown--wrap cells widths))
         (height (apply #'max (mapcar #'length wrapped))))
    (mapconcat
     (lambda (i)
       (string-trim-right
        (mapconcat (lambda (pair)
                     (km/markdown--pad (or (nth i (car pair)) "") (cdr pair)))
                   (seq-mapn #'cons wrapped widths)
                   " │ ")))
     (number-sequence 0 (1- height))
     "\n")))

(defun km/markdown--render-table (text)
  (let* ((lines (seq-remove (lambda (l) (string-match-p "\\`[ \t|:-]+\\'" l))
                            (split-string text "\n" t)))
         (rows (mapcar #'km/markdown--table-cells lines))
         (n (apply #'max (mapcar #'length rows)))
         (rows (mapcar (lambda (r) (append r (make-list (- n (length r)) ""))) rows))
         (natural (apply #'seq-mapn
                         (lambda (&rest col) (apply #'max (mapcar #'string-width col)))
                         rows))
         (widths (km/markdown--fit-widths natural
                                          (- km/markdown-table-width (* 3 (1- n)))))
         (rule (mapconcat (lambda (w) (make-string w ?─)) widths "─┼─")))
    (concat
     (propertize (km/markdown--render-row (car rows) widths)
                 'face '(bold markdown-table-face))
     "\n"
     (propertize (concat rule "\n"
                         (mapconcat (lambda (r) (km/markdown--render-row r widths))
                                    (cdr rows) "\n"))
                 'face 'markdown-table-face))))

(defun km/markdown-remove-table-overlays ()
  (remove-overlays (point-min) (point-max) 'km-table t))

(defun km/markdown-render-tables ()
  "Display each table in the buffer as rendered text via overlays."
  (km/markdown-remove-table-overlays)
  (save-excursion
    (goto-char (point-min))
    (while (re-search-forward "^[ \t]*|" nil t)
      (let ((beg (line-beginning-position)))
        (if (markdown-code-block-at-pos beg)
            (forward-line 1)
          (goto-char beg)
          (while (and (not (eobp)) (looking-at-p "^[ \t]*|"))
            (forward-line 1))
          (let* ((end (save-excursion (skip-chars-backward "\n") (point)))
                 (ov (make-overlay beg end)))
            (overlay-put ov 'km-table t)
            (overlay-put ov 'display
                         (km/markdown--render-table
                          (buffer-substring-no-properties beg end)))))))))

;;;; View mode

(defun km/markdown-reading-setup ()
  (display-line-numbers-mode -1)
  (olivetti-mode 1)
  (mixed-pitch-mode 1)
  (visual-line-mode 1)
  (markdown-display-inline-images)
  (km/markdown-render-tables)
  (add-hook 'change-major-mode-hook #'km/markdown-remove-table-overlays nil t))

(defun km/markdown-toggle-view ()
  "Toggle between editing and reading view."
  (interactive)
  (pcase major-mode
    ('markdown-view-mode (markdown-mode))
    ('gfm-view-mode      (gfm-mode))
    ('gfm-mode           (gfm-view-mode))
    (_                   (markdown-view-mode))))

(use-package markdown-mode
  :ensure t
  :custom
  (markdown-header-scaling t)
  (markdown-header-scaling-values '(1.6 1.4 1.2 1.1 1.0 1.0))
  (markdown-fontify-code-blocks-natively t)
  (markdown-hide-urls t)
  (markdown-display-remote-images t)
  (markdown-max-image-size '(800 . 800))
  :hook ((markdown-view-mode gfm-view-mode) . km/markdown-reading-setup)
  :bind (:map markdown-mode-map
              ("C-c v" . km/markdown-toggle-view)))

(provide 'km-markdown-view)
;;; km-markdown-view.el ends here
