import {
  type MouseEvent as ReactMouseEvent,
  useEffect,
  useRef,
  useState,
} from 'react';

/** Local, frame-limited dragging with one server action on release. */
export function useBoardDrag<T>(
  initialValue: T,
  zoom: number,
  move: (start: T, dx: number, dy: number) => T,
  onDrop: (value: T) => void,
) {
  const [value, setValue] = useState(initialValue);
  const [dragging, setDragging] = useState(false);
  const valueRef = useRef(value);
  const callbacks = useRef({ move, onDrop, initialValue });
  callbacks.current = { move, onDrop, initialValue };
  const start = useRef<{ mouseX: number; mouseY: number; value: T } | null>(
    null,
  );

  useEffect(() => {
    if (!start.current) {
      valueRef.current = initialValue;
      setValue(initialValue);
    }
  }, [initialValue]);

  useEffect(() => {
    if (!dragging) {
      return;
    }
    let frame: number | null = null;
    let moved = false;
    const update = (event: MouseEvent) => {
      const origin = start.current;
      if (!origin) {
        return;
      }
      const dx = event.clientX - origin.mouseX;
      const dy = event.clientY - origin.mouseY;
      moved ||= Math.abs(dx) > 2 || Math.abs(dy) > 2;
      if (moved) {
        valueRef.current = callbacks.current.move(
          origin.value,
          dx / zoom,
          dy / zoom,
        );
      }
    };
    const cancelFrame = () => {
      if (frame !== null) {
        window.cancelAnimationFrame(frame);
        frame = null;
      }
    };
    const handleMove = (event: MouseEvent) => {
      update(event);
      if (moved && frame === null) {
        frame = window.requestAnimationFrame(() => {
          frame = null;
          setValue(valueRef.current);
        });
      }
    };
    const handleUp = (event: MouseEvent) => {
      if (event.button !== 0) {
        return;
      }
      update(event);
      cancelFrame();
      start.current = null;
      setDragging(false);
      if (moved) {
        setValue(valueRef.current);
        callbacks.current.onDrop(valueRef.current);
      }
    };
    const handleBlur = () => {
      cancelFrame();
      start.current = null;
      valueRef.current = callbacks.current.initialValue;
      setValue(valueRef.current);
      setDragging(false);
    };
    window.addEventListener('mousemove', handleMove, true);
    window.addEventListener('mouseup', handleUp, true);
    window.addEventListener('blur', handleBlur);
    return () => {
      cancelFrame();
      window.removeEventListener('mousemove', handleMove, true);
      window.removeEventListener('mouseup', handleUp, true);
      window.removeEventListener('blur', handleBlur);
    };
  }, [dragging, zoom]);

  const startDrag = (event: ReactMouseEvent) => {
    if (event.button !== 0) {
      return;
    }
    event.stopPropagation();
    event.preventDefault();
    start.current = {
      mouseX: event.clientX,
      mouseY: event.clientY,
      value: valueRef.current,
    };
    setDragging(true);
  };

  return { value, startDrag, dragging };
}
