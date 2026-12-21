import { useEffect, useState } from 'react';
import { Box } from 'tgui-core/components';
import { classes } from 'tgui-core/react';

import type { Coordinates } from '../common/Connections';
import type { DataEvidence } from './types';

type Props = {
  evidence: DataEvidence;
  isConnecting: boolean;
  onStartConnecting: (evidence: DataEvidence, mousePos: Coordinates) => void;
  onPinMouseUp: (evidence: DataEvidence) => void;
};

export function Pin(props: Props) {
  const { evidence } = props;
  const [creatingString, setCreatingString] = useState(false);

  const handleMouseDown = (event: React.MouseEvent<HTMLDivElement>) => {
    event.stopPropagation();
    if (event.button !== 0 || props.isConnecting) {
      return;
    }
    event.preventDefault();
    setCreatingString(true);
    props.onStartConnecting(evidence, {
      x: event.clientX,
      y: event.clientY,
    });
  };

  useEffect(() => {
    if (!creatingString) {
      return;
    }

    const handleMouseUp = () => {
      setCreatingString(false);
    };
    window.addEventListener('mouseup', handleMouseUp, true);
    window.addEventListener('blur', handleMouseUp);
    return () => {
      window.removeEventListener('mouseup', handleMouseUp, true);
      window.removeEventListener('blur', handleMouseUp);
    };
  }, [creatingString]);

  return (
    <Box
      className={classes([
        'Evidence__Pin',
        creatingString && 'Evidence__Pin--connecting',
      ])}
      onMouseDown={handleMouseDown}
      onMouseUp={(event) => {
        event.stopPropagation();
        if (event.button === 0) {
          props.onPinMouseUp(evidence);
        }
      }}
    />
  );
}
