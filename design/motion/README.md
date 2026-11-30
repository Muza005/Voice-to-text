# Motion references

Original animation code that the Voice to text interface follows. Each file is copied
unchanged from https://designbookmark.com/motion (the `.html` files open directly in a
browser) or from Kokonut UI (the `.tsx` files, MIT licence, need React, motion and
Tailwind). The app reproduces these timings, springs and behaviours.

| File | Used for |
|---|---|
| thinking-sphere.html | Result pane: idle, processing (yellow, same speed) and reveal |
| voice-input.tsx | Recording wave, empty input pane |
| sidebar-collapse.html | History and Settings sidebars |
| spring-dropdown.html | Every dropdown and the ⋯ menu |
| dust-delete.html | Deleting history cards |
| hold-to-publish.html | Hold to archive, delete or restore |
| copy-button.html | Every copy button |
| jelly-slider.html | Paraphrase length slider |
| smooth-tab.tsx, tab-pill.html | Mode switch |
| segmented-control.html | Theme, script and other segmented choices |
| toggle-switch.html | Settings switches |
| notification-stack.tsx | Toasts |
| storage-meter.html | Usage page |
| step-progress.html | Recording progress bar, update install steps |
| letter-limit.html | Character counter |
| thinking-text.tsx | "Paraphrasing…" shimmer text |
| file-drop.html | Dropping an audio file |
| date-range.html | History: period filter (calendar next to the search) |
| morph-island.html | Floating recording indicator: record, recognise, copied |
| springy-input.html | OpenAI key field |

Tags follow `../components/tag-fold.md` (arrow tag with a folded corner): filter tags in the
History sidebar and the small tags on records.

`../prototype/` holds the code the design canvas runs: `kit.js` (the spring engine and all the
components above, driven by the screen's state), `sphere.js` and `voice.js`.

| save-button.uiverse.txt | "Сохранить" button (Uiverse bookmarkBtn, restyled to the app and the accent colour) |

`../icons/` holds the Lucide Animated icons used across the app (MIT, https://lucide-animated.com,
source https://github.com/pqoqubbw/icons). `../prototype/icons.js` is the same set converted for
the canvas: the svg plus each element's motion variants, played on hover by `kit.js`.
| `dynamic-menu.html` | Настройки режима в выдвижной панели: выбранная вкладка вырастает в окно (ширина 320/26, высота 240/22, полоски в крестик 380/24, строки 260/22 с задержкой 45–50 мс) |
