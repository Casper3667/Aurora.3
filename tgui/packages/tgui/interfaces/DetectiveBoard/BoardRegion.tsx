import { useEffect, useRef, useState } from 'react';
import { Button } from 'tgui-core/components';

import { useBackend } from '../../backend';
import type { DataRegion } from './types';

type Props = {
  region: DataRegion;
  zoom: number;
};

export function BoardRegion({ region, zoom }: Props) {
  const { act } = useBackend();
  const [geometry, setGeometry] = useState(region);
  const interaction = useRef<{
    mode: 'move' | 'resize';
    mouseX: number;
    mouseY: number;
    start: DataRegion;
  } | null>(null);

  useEffect(() => setGeometry(region), [
    region.x,
    region.y,
    region.width,
    region.height,
    region.name,
    region.color,
  ]);

  useEffect(() => {
    const handleMouseMove = (event: MouseEvent) => {
      const current = interaction.current;
      if (!current) {
        return;
      }
      const dx = (event.clientX - current.mouseX) / zoom;
      const dy = (event.clientY - current.mouseY) / zoom;
      setGeometry((oldGeometry) => ({
        ...oldGeometry,
        x:
          current.mode === 'move'
            ? Math.max(0, current.start.x + dx)
            : current.start.x,
        y:
          current.mode === 'move'
            ? Math.max(0, current.start.y + dy)
            : current.start.y,
        width:
          current.mode === 'resize'
            ? Math.max(180, current.start.width + dx)
            : current.start.width,
        height:
          current.mode === 'resize'
            ? Math.max(120, current.start.height + dy)
            : current.start.height,
      }));
    };
    const handleMouseUp = () => {
      if (!interaction.current) {
        return;
      }
      interaction.current = null;
      setGeometry((current) => {
        act('set_region_geometry', {
          region_ref: region.ref,
          x: current.x,
          y: current.y,
          width: current.width,
          height: current.height,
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
  }, [zoom, region.ref]);

  const startInteraction = (
    event: React.MouseEvent,
    mode: 'move' | 'resize',
  ) => {
    event.stopPropagation();
    event.preventDefault();
    interaction.current = {
      mode,
      mouseX: event.clientX,
      mouseY: event.clientY,
      start: geometry,
    };
  };

  return (
    <div
      className={`BoardRegion BoardRegion--${geometry.color}`}
      style={{
        left: `${geometry.x}px`,
        top: `${geometry.y}px`,
        width: `${geometry.width}px`,
        height: `${geometry.height}px`,
      }}
      onMouseDown={(event) => event.stopPropagation()}
    >
      <div
        className="BoardRegion__Header"
        onMouseDown={(event) => startInteraction(event, 'move')}
      >
        <span>{geometry.name}</span>
        <span>
          <Button
            compact
            color="transparent"
            icon="pen"
            iconColor="black"
            tooltip="Edit region"
            onMouseDown={(event) => event.stopPropagation()}
            onClick={() => act('edit_region', { region_ref: region.ref })}
          />
          <Button
            compact
            color="transparent"
            icon="times"
            iconColor="red"
            tooltip="Remove region"
            onMouseDown={(event) => event.stopPropagation()}
            onClick={() => act('remove_region', { region_ref: region.ref })}
          />
        </span>
      </div>
      <div
        className="BoardRegion__Resize"
        onMouseDown={(event) => startInteraction(event, 'resize')}
      />
    </div>
  );
}
