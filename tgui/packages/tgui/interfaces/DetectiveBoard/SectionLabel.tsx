import { useEffect, useRef, useState } from 'react';
import { Button } from 'tgui-core/components';

import { useBackend } from '../../backend';
import type { DataSectionLabel } from './types';

type Props = {
  label: DataSectionLabel;
  zoom: number;
};

export function SectionLabel({ label, zoom }: Props) {
  const { act } = useBackend();
  const [position, setPosition] = useState({ x: label.x, y: label.y });
  const dragStart = useRef<{
    mouseX: number;
    mouseY: number;
    x: number;
    y: number;
  } | null>(null);

  useEffect(() => setPosition({ x: label.x, y: label.y }), [label.x, label.y]);

  useEffect(() => {
    const handleMouseMove = (event: MouseEvent) => {
      const start = dragStart.current;
      if (!start) {
        return;
      }
      setPosition({
        x: Math.max(0, start.x + (event.clientX - start.mouseX) / zoom),
        y: Math.max(0, start.y + (event.clientY - start.mouseY) / zoom),
      });
    };
    const handleMouseUp = () => {
      if (!dragStart.current) {
        return;
      }
      dragStart.current = null;
      setPosition((current) => {
        act('set_section_label_coords', {
          label_ref: label.ref,
          x: current.x,
          y: current.y,
        });
        return current;
      });
    };
    window.addEventListener('mousemove', handleMouseMove);
    window.addEventListener('mouseup', handleMouseUp);
    return () => {
      window.removeEventListener('mousemove', handleMouseMove);
      window.removeEventListener('mouseup', handleMouseUp);
    };
  }, [zoom, label.ref]);

  return (
    <div
      className={`BoardLabel BoardLabel--${label.color}`}
      style={{ left: `${position.x}px`, top: `${position.y}px` }}
      onMouseDown={(event) => {
        event.stopPropagation();
        dragStart.current = {
          mouseX: event.clientX,
          mouseY: event.clientY,
          ...position,
        };
      }}
    >
      <span>{label.text}</span>
      <Button
        compact
        color="transparent"
        icon="pen"
        iconColor="black"
        tooltip="Edit heading"
        onMouseDown={(event) => event.stopPropagation()}
        onClick={() => act('edit_section_label', { label_ref: label.ref })}
      />
      <Button
        compact
        color="transparent"
        icon="times"
        iconColor="red"
        tooltip="Remove heading"
        onMouseDown={(event) => event.stopPropagation()}
        onClick={() => act('remove_section_label', { label_ref: label.ref })}
      />
    </div>
  );
}
