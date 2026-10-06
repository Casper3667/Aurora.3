import { useEffect, useState } from 'react';
import { Box } from 'tgui-core/components';
import { classes } from 'tgui-core/react';

import type { Coordinates } from '../common/Connections';
import type { DataEvidence } from './types';

type Props = {
  evidence: DataEvidence;
  isConnecting: boolean;
  onStartConnecting: (evidence: DataEvidence, mousePos: Coordinates) => void;
  onConnected: (evidence: DataEvidence) => void;
  onPinMouseUp: (evidence: DataEvidence) => void;
};

export function Pin(props: Props) {
  const { evidence } = props;
  const [creatingString, setCreatingString] = useState(false);

  const handleMouseDown = (event: React.MouseEvent<HTMLDivElement>) => {
    event.stopPropagation();
    if (props.isConnecting) {
      return;
    }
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
      props.onConnected(evidence);
    };
    window.addEventListener('mouseup', handleMouseUp);
    return () => window.removeEventListener('mouseup', handleMouseUp);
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
        props.onPinMouseUp(evidence);
      }}
    />
  );
}
