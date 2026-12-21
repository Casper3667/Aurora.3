import { memo, useMemo } from 'react';
import { Button } from 'tgui-core/components';

import { useBackend } from '../../backend';
import type { DataSectionLabel } from './types';
import { useBoardDrag } from './useBoardDrag';

type Props = {
  label: DataSectionLabel;
  zoom: number;
};

export const SectionLabel = memo(function SectionLabel({ label, zoom }: Props) {
  const { act } = useBackend();
  const initialPosition = useMemo(
    () => ({ x: label.x, y: label.y }),
    [label.x, label.y],
  );
  const { value: position, startDrag } = useBoardDrag(
    initialPosition,
    zoom,
    (start, dx, dy) => ({
      x: Math.max(0, Math.min(2600, start.x + dx)),
      y: Math.max(0, Math.min(2000, start.y + dy)),
    }),
    (value) =>
      act('set_section_label_coords', { label_ref: label.ref, ...value }),
  );

  return (
    <div
      className={`BoardLabel BoardLabel--${label.color}`}
      style={{ left: `${position.x}px`, top: `${position.y}px` }}
      onMouseDown={startDrag}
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
});
