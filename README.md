# tab-line-dnd

Drag tabs of the built-in Emacs `tab-line-mode` to other windows, and into new splits.

![Dragging a tab to the right half of its window](images/screenshot.png)

- Drop a tab near an edge of a window to split it there, or in the middle to move the tab into that window.
- A highlight shows where the tab will go. `Esc` or `C-g` cancels.
- A window closes when its last tab is moved away.
- Dragging within the tab line still reorders tabs, as Emacs does by default.
- Other commands can use the same gesture, for example to drag files out of a file tree.

## Requirements

- Emacs 30.1 or later (tested on 31.1 on Linux with X11)
- A graphical frame. In a terminal, clicking a tab selects it as usual.
- `tab-line-tabs-function` set to `tab-line-tabs-fixed-window-buffers` (the default) or `tab-line-tabs-window-buffers`. With the other functions tabs do not belong to a window, so they cannot be moved.

It has not been tested on macOS, Windows, or Wayland builds (`--with-pgtk`). Reports are welcome.

## Installation

```elisp
(use-package tab-line-dnd
  :vc (:url "https://github.com/kuratas/tab-line-dnd" :rev :newest)
  :config
  (global-tab-line-mode 1)
  (tab-line-dnd-mode 1))
```

## Options

| Variable | Default | Meaning |
|---|---|---|
| `tab-line-dnd-min-split-width` | `40` | Windows this many columns wide or narrower are not split side by side |
| `tab-line-dnd-min-split-height` | `12` | Windows this many lines high or lower are not split one above the other |
| `tab-line-dnd-labels` | English text | Text in the highlight for each place to drop |
| `tab-line-dnd-drop-functions` | `nil` | Functions called with the buffer after a drop |

The faces are `tab-line-dnd-highlight` and `tab-line-dnd-border`.

Side windows and dedicated windows are never drop targets.

To show the text in another language, set the labels:

```elisp
(setq tab-line-dnd-labels
      '((left . "← 左に分割") (right . "右に分割 →")
        (above . "↑ 上に分割") (below . "↓ 下に分割")
        (center . "ここに開く")))
```

## Dragging from other places

Two functions make up the gesture. Call them from a command bound to `<down-mouse-1>`.

- `(tab-line-dnd-read-target SOURCE)` follows the mouse until the button is released. It returns where to drop, or `nil` if the drag was cancelled or was only a click. `SOURCE` is the window the drag starts from.
- `(tab-line-dnd-drop BUFFER TARGET)` shows the buffer there.

This lets you drag files out of [treemacs](https://github.com/Alexander-Miller/treemacs):

```elisp
(defun my/treemacs-drag (event)
  "Select the line at EVENT, and open its file where it is dropped."
  (interactive "e")
  (treemacs-leftclick-action event)
  (when-let* ((button (treemacs-current-button))
              (path (treemacs-button-get button :path))
              ((stringp path))
              ((file-regular-p path))
              (target (tab-line-dnd-read-target (selected-window))))
    (tab-line-dnd-drop (find-file-noselect path) target)))

(with-eval-after-load 'treemacs
  (keymap-set treemacs-mode-map "<down-mouse-1>" #'my/treemacs-drag))
```

## Development

```sh
emacs --batch -L . -l test/tab-line-dnd-test.el -f ert-run-tests-batch-and-exit
```

## Author

Shinsuke Kurata

## License

GPL-3.0-or-later
