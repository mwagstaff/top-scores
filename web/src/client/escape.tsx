import { useLayoutEffect, useRef, useState, type ReactNode } from 'react';

// Native modal dialogs handle Escape via their cancel event. For other layers,
// dismiss the most recently opened one at the highest visible level.
const layers = new Map<() => void, number>();
const priority = { section: 0, panel: 1, popover: 2, dialog: 3 };

function dismiss(event: KeyboardEvent) {
  if (event.key !== 'Escape' || event.defaultPrevented || event.repeat || event.isComposing ||
      event.altKey || event.ctrlKey || event.metaKey || event.shiftKey || document.querySelector?.('dialog[open]')) return;
  let close: (() => void) | undefined;
  let highest = -1;
  layers.forEach((level, handler) => {
    if (level >= highest) { close = handler; highest = level; }
  });
  if (close) {
    event.preventDefault();
    close();
  }
}

export function useEscapeDismiss(open: boolean, close: () => void, level: keyof typeof priority = 'panel') {
  const latest = useRef(close);
  useLayoutEffect(() => { latest.current = close; });
  useLayoutEffect(() => {
    if (!open || typeof document === 'undefined') return;
    const handler = () => latest.current();
    layers.set(handler, priority[level]);
    document.addEventListener('keydown', dismiss);
    return () => {
      layers.delete(handler);
      if (!layers.size) document.removeEventListener('keydown', dismiss);
    };
  }, [open, level]);
}

// Keep native summary toggling and focus behaviour for expandable details.
export function EscapeDetails({ children, className, open }: { children: ReactNode; className?: string; open?: boolean }) {
  const ref = useRef<HTMLDetailsElement>(null);
  const [expanded, setExpanded] = useState(false);
  useEscapeDismiss(expanded, () => {
    if (!ref.current) return;
    ref.current.open = false;
    ref.current.querySelector('summary')?.focus();
  });
  return <details ref={ref} className={className} open={open}
    onToggle={event => setExpanded(event.currentTarget.open)}>{children}</details>;
}
