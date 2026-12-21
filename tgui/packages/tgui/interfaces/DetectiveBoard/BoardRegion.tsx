import { memo, useMemo, useRef } from 'react';
import { Button } from 'tgui-core/components';

import { useBackend } from '../../backend';
import type { DataRegion } from './types';
import { useBoardDrag } from './useBoardDrag';

type Props = {
  region: DataRegion;
  zoom: number;
};

export const BoardRegion = memo(function BoardRegion({ region, zoom }: Props) {
  const { act } = useBackend();
  const mode = useRef<'move' | 'resize'>('move');
  const initialGeometry = useMemo(
    () => ({
      x: region.x,
      y: region.y,
      width: region.width,
      height: region.height,
    }),
    [region.x, region.y, region.width, region.height],
  );
  const { value: geometry, startDrag } = useBoardDrag(
    initialGeometry,
    zoom,
    (start, dx, dy) => ({
      x:
        mode.current === 'move'
          ? Math.max(0, Math.min(2600, start.x + dx))
          : start.x,
      y:
        mode.current === 'move'
          ? Math.max(0, Math.min(2000, start.y + dy))
          : start.y,
      width:
        mode.current === 'resize'
          ? Math.max(180, Math.min(1800, start.width + dx))
          : start.width,
      height:
        mode.current === 'resize'
          ? Math.max(120, Math.min(1400, start.height + dy))
          : start.height,
    }),
    (value) => act('set_region_geometry', { region_ref: region.ref, ...value }),
  );
  const startInteraction = (
    event: React.MouseEvent,
    nextMode: 'move' | 'resize',
  ) => {
    if (event.button === 0) {
      mode.current = nextMode;
      startDrag(event);
    }
  };

  return (
    <div
      className={`BoardRegion BoardRegion--${region.color}`}
      style={{
        left: `${geometry.x}px`,
        top: `${geometry.y}px`,
        width: `${geometry.width}px`,
        height: `${geometry.height}px`,
      }}
    >
      <div
        className="BoardRegion__Header"
        onMouseDown={(event) => startInteraction(event, 'move')}
      >
        <span>{region.name}</span>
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
});
