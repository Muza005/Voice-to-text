# Тег «Стрелка с загнутым уголком» — задание для ИИ

> Вставь этот файл целиком в чат с ИИ-ассистентом (Claude, Cursor, Copilot и т.п.).
> Внутри: задача, точная спецификация, HTML-шаблон, готовый CSS и короткий JS для выбора тега.

---

## 1. Задача (промпт)

Добавь в проект компонент тега «стрелка с загнутым уголком». Теги используются в приложении для
сохранения текстовых и голосовых записей: список тегов-фильтров в боковой панели и уменьшенные
теги на карточках записей. Используй готовый CSS из раздела 4 **без изменений формы и размеров**,
адаптируй только под стек проекта (React / Vue / чистый HTML — как принято в проекте).

Требования:
1. Один компонент `Tag` с пропсами: `label`, `color` (одна из палитры), `size` (`md` | `sm`),
   `active` (boolean), `onClick` (для md).
2. `md` — в боковой панели (кнопка-фильтр, `<button>`), `sm` — на карточке записи (`<span>`).
3. Цвет передаётся через CSS-переменную `--c` в формате `"R G B"`.
4. Выбранный тег — класс `is-active`; остальные теги внутри `.tag-list` автоматически приглушаются.
5. Не переписывай форму на другие техники (border-трюки, SVG целиком, canvas) — текущая реализация
   уже без швов и с плавной анимацией.
6. Не используй полупиксельные сдвиги текста — только целые пиксели.

---

## 2. Спецификация

**Форма**
- Слева наконечник-стрелка под 45°, глубина = половина высоты тега (12 px при высоте 24).
  Все углы скруглены (вершина ≈1.5 px, стык с телом ≈1 px).
- Справа прямой край со скруглением 3 px. Правый верхний угол срезан по диагонали,
  на срезе — треугольник «загиба»: цвет тега, затемнённый на 40%.

**Размеры**

| | md (список) | sm (на записи) |
|---|---|---|
| Высота | 24 px | 18 px |
| Загиб | 8 px | 6 px |
| Текст | 11 px, 600 | 10 px, 600 |
| Отступы текста (слева / справа) | 20 / 16 px | 14 / 11 px |
| Сдвиг текста вниз (оптический центр) | 1 px | 0 |

Текст белый, по центру между наконечником и уголком. Шрифт Inter (или системный).
Расстояние между тегами 6 px (md) и 5 px (sm).

**Палитра** — одинаковая для тёмной и светлой темы, белый текст:

| Цвет | HEX | `--c` |
|---|---|---|
| Индиго | `#534CE0` | `83 76 224` |
| Фиолетовый | `#8A43D6` | `138 67 214` |
| Синий | `#2F6FD6` | `47 111 214` |
| Бирюза | `#127F8A` | `18 127 138` |
| Зелёный | `#13805F` | `19 128 95` |
| Янтарь | `#A8620A` | `168 98 10` |
| Оранжевый | `#C2560F` | `194 86 15` |
| Красный | `#D23F3F` | `210 63 63` |
| Розовый | `#C2417F` | `194 65 127` |
| Графит | `#5B6478` | `91 100 120` |

**Состояния**
- **Наведение:** уголок плавно разгибается (загиб → 0, тег становится прямоугольником со
  скруглением 3 px справа), фон чуть светлее. 300 мс, `cubic-bezier(.2,.8,.2,1)`.
  При уходе курсора — обратная анимация.
- **Выбран:** тег остаётся ярким, остальные в списке — `opacity: .45` (при наведении `.8`).
- **Фокус с клавиатуры:** фон светлее (обычный outline обрезается формой).

**Как устроено**
- Наконечник — `mask` со SVG-картинкой наконечника + прямоугольник тела; слои перекрываются
  на 1 px, поэтому швов нет.
- Срез уголка — одна `clip-path: polygon(...)` с размером `var(--f)`.
- Загиб — `::after` размером `var(--f) × var(--f)`, треугольник через `clip-path`.
- `--f` зарегистрирована через `@property`, поэтому анимируется через `transition`.
  Поддержка: Chrome/Edge 85+, Safari 16.4+, Firefox 128+. В старых браузерах уголок
  разгибается без анимации.

---

## 3. HTML-шаблон

```html
<!-- Боковая панель: теги-фильтры -->
<div class="tag-list">
  <button class="tag-fold" type="button" aria-pressed="false" style="--c:168 98 10"><span>Идеи</span></button>
  <button class="tag-fold" type="button" aria-pressed="false" style="--c:194 65 127"><span>Промпты</span></button>
  <button class="tag-fold" type="button" aria-pressed="false" style="--c:19 128 95"><span>Учёба</span></button>
  <button class="tag-fold is-active" type="button" aria-pressed="true" style="--c:83 76 224"><span>Работа</span></button>
  <button class="tag-fold" type="button" aria-pressed="false" style="--c:210 63 63"><span>Главное</span></button>
</div>

<!-- Карточка записи: уменьшенные теги -->
<div class="record-tags">
  <span class="tag-fold tag-fold--sm" style="--c:19 128 95"><span>Учёба</span></span>
  <span class="tag-fold tag-fold--sm" style="--c:210 63 63"><span>Главное</span></span>
</div>
```

Текст тега обязательно внутри вложенного `<span>` — на нём сдвиг к оптическому центру.

---

## 4. CSS (готовый, использовать как есть)

```css
/* =====================================================================
   Тег «Стрелка с загнутым уголком» (вариант 35)
   Разметка:
     <div class="tag-list">
       <button class="tag-fold is-active" style="--c:83 76 224"><span>Работа</span></button>
     </div>
     На записи — уменьшенный:  <span class="tag-fold tag-fold--sm" style="--c:…"><span>Работа</span></span>
   --c        цвет тега "R G B" (белый текст, одинаково в тёмной и светлой теме)
   .is-active выбранный тег; остальные в .tag-list приглушаются
   Палитра: индиго 83 76 224 · фиолетовый 138 67 214 · синий 47 111 214
            бирюза 18 127 138 · зелёный 19 128 95 · янтарь 168 98 10
            оранжевый 194 86 15 · красный 210 63 63 · розовый 194 65 127
            графит 91 100 120
   ===================================================================== */

/* размер загиба — анимируемая переменная */
@property --f{syntax:"<length>";inherits:true;initial-value:8px}

.tag-fold{
  --c:83 76 224;
  --f:8px;   /* размер загнутого уголка */
  --a:13px;  /* где наконечник переходит в тело */
  --tip:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 14 24'%3E%3Cpath d='M14 0H13Q12 0 11.3 .7L1.2 10.8Q0 12 1.2 13.2L11.3 23.3Q12 24 13 24H14Z'/%3E%3C/svg%3E");
  position:relative;display:inline-flex;align-items:center;justify-content:center;
  height:24px;padding:0 16px 0 20px;margin:0;box-sizing:border-box;border:0;
  border-radius:0 3px 3px 0;
  background:rgb(var(--c));color:#fff;
  font:600 11px/1 Inter,system-ui,sans-serif;white-space:nowrap;cursor:pointer;
  /* наконечник (SVG со скруглениями) + тело; слои перекрываются на 1 px — без швов */
  -webkit-mask:var(--tip) 0 0/auto 100% no-repeat,linear-gradient(#000 0 0) var(--a) 0/calc(100% - var(--a)) 100% no-repeat;
          mask:var(--tip) 0 0/auto 100% no-repeat,linear-gradient(#000 0 0) var(--a) 0/calc(100% - var(--a)) 100% no-repeat;
  /* срез уголка одной фигурой — не даёт белых полос при анимации */
  clip-path:polygon(0 0,calc(100% - var(--f)) 0,100% var(--f),100% 100%,0 100%);
  transition:--f .3s cubic-bezier(.2,.8,.2,1),background-color .2s,opacity .2s;
}
/* сам загиб — затемнённый треугольник */
.tag-fold::after{
  content:"";position:absolute;top:0;right:0;width:var(--f);height:var(--f);
  background:color-mix(in srgb,rgb(var(--c)) 60%,#000);
  border-bottom-left-radius:2px;
  clip-path:polygon(0 0,100% 100%,0 100%);
}
/* текст по центру между наконечником и уголком, на оптическом центре */
.tag-fold>span{position:relative;top:1px}

/* наведение: уголок плавно разгибается */
.tag-fold:hover,.tag-fold.is-hover{--f:0px;background:color-mix(in srgb,rgb(var(--c)) 88%,#fff)}

/* выбор: выбранный яркий, остальные приглушены */
.tag-list:has(.is-active) .tag-fold:not(.is-active),.tag-fold.is-dim{opacity:.45}
.tag-list:has(.is-active) .tag-fold:not(.is-active):hover{opacity:.8}

/* уменьшенный — на записи */
.tag-fold--sm{--f:6px;--a:10px;height:18px;padding:0 11px 0 14px;font-size:10px;cursor:default}
.tag-fold--sm>span{top:0}
.tag-fold--sm::after{border-bottom-left-radius:1.5px}

.tag-fold:focus-visible{outline:none;background:color-mix(in srgb,rgb(var(--c)) 80%,#fff)}

/* Контейнеры */
.tag-list{display:flex;flex-wrap:wrap;gap:6px}
.record-tags{display:inline-flex;align-items:center;gap:5px}
```

---

## 5. JS: выбор тега (если в проекте нет своего состояния)

```js
document.querySelectorAll('.tag-list').forEach((list) => {
  list.addEventListener('click', (e) => {
    const tag = e.target.closest('.tag-fold');
    if (!tag) return;
    const wasActive = tag.classList.contains('is-active');
    list.querySelectorAll('.tag-fold').forEach((t) => {
      t.classList.remove('is-active');
      t.setAttribute('aria-pressed', 'false');
    });
    if (!wasActive) { // повторный клик снимает фильтр
      tag.classList.add('is-active');
      tag.setAttribute('aria-pressed', 'true');
    }
  });
});
```

Для React/Vue: храни `activeTagId` в состоянии и ставь `is-active` / `aria-pressed` по нему.

---

## 6. Пример компонента (React)

```tsx
type TagColor = 'indigo'|'violet'|'blue'|'teal'|'green'|'amber'|'orange'|'red'|'pink'|'slate';

const COLORS: Record<TagColor, string> = {
  indigo: '83 76 224', violet: '138 67 214', blue: '47 111 214', teal: '18 127 138',
  green: '19 128 95', amber: '168 98 10', orange: '194 86 15', red: '210 63 63',
  pink: '194 65 127', slate: '91 100 120',
};

type TagProps = {
  label: string;
  color: TagColor;
  size?: 'md' | 'sm';
  active?: boolean;
  onClick?: () => void;
};

export function Tag({ label, color, size = 'md', active = false, onClick }: TagProps) {
  const style = { '--c': COLORS[color] } as React.CSSProperties;
  if (size === 'sm') {
    return <span className="tag-fold tag-fold--sm" style={style}><span>{label}</span></span>;
  }
  return (
    <button
      type="button"
      className={'tag-fold' + (active ? ' is-active' : '')}
      aria-pressed={active}
      style={style}
      onClick={onClick}
    >
      <span>{label}</span>
    </button>
  );
}
```

---

## 7. Проверка после внедрения

- [ ] На стыке наконечника и тела нет ступеньки, на правом краю нет белых полос.
- [ ] При наведении уголок плавно разгибается и плавно возвращается.
- [ ] При выборе тега остальные в списке приглушаются; повторный клик снимает выбор.
- [ ] Текст по центру, не прилипает ни к наконечнику, ни к уголку.
- [ ] Теги одинаково выглядят на тёмном и светлом фоне.
- [ ] Маленькие теги на записях стоят на одной линии с соседними элементами
      (высота соседних плашек — целое число пикселей, лучше 18 px).
