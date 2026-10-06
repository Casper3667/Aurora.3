import { useEffect, useMemo, useRef, useState } from 'react';
import { Box, Button, Flex } from 'tgui-core/components';

import { useBackend } from '../../backend';
import type { Coordinates } from '../common/Connections';
import { Pin } from './Pin';
import type { DataEvidence, EvidenceFn } from './types';

type Props = {
  caseRef: string;
  evidence: DataEvidence;
  isConnecting: boolean;
  zoom: number;
  onEvidenceRemoved: EvidenceFn;
  onMoving: (evidence: DataEvidence, position: Coordinates) => void;
  onPinConnected: EvidenceFn;
  onPinMouseUp: EvidenceFn;
  onPinStartConnecting: (
    evidence: DataEvidence,
    mousePos: Coordinates,
  ) => void;
};

export function Evidence(props: Props) {
  const { act } = useBackend();
  const { evidence, caseRef } = props;
  const [dragging, setDragging] = useState(false);
  const [canDrag, setCanDrag] = useState(true);
  const [dragPosition, setDragPosition] = useState<Coordinates>({
    x: evidence.x,
    y: evidence.y,
  });
  const [lastMousePosition, setLastMousePosition] =
    useState<Coordinates | null>(null);
  const didDrag = useRef(false);
  const dragStartMousePosition = useRef<Coordinates | null>(null);
  const randomRotation = useMemo(() => Math.random() * 2 - 1, []);

  const handleMouseDown = (event: React.MouseEvent<HTMLDivElement>) => {
    if (props.isConnecting) {
      event.stopPropagation();
      return;
    }
    if (!canDrag) {
      return;
    }
    didDrag.current = false;
    dragStartMousePosition.current = {
      x: event.screenX,
      y: event.screenY,
    };
    setDragging(true);
    setLastMousePosition({ x: event.screenX, y: event.screenY });
  };

  useEffect(() => {
    if (!dragging) {
      return;
    }

    const handleMouseUp = (event: MouseEvent) => {
      if (canDrag && lastMousePosition) {
        const finalPosition = {
          x:
            dragPosition.x -
            (lastMousePosition.x - event.screenX) / props.zoom,
          y:
            dragPosition.y -
            (lastMousePosition.y - event.screenY) / props.zoom,
        };
        setDragPosition(finalPosition);
        act('set_evidence_coords', {
          evidence_ref: evidence.ref,
          case_ref: caseRef,
          rel_x: finalPosition.x,
          rel_y: finalPosition.y,
        });
        props.onMoving(evidence, finalPosition);
      }
      setDragging(false);
      setLastMousePosition(null);
      if (didDrag.current) {
        window.setTimeout(() => {
          didDrag.current = false;
          dragStartMousePosition.current = null;
        }, 0);
      } else {
        dragStartMousePosition.current = null;
      }
    };

    window.addEventListener('mouseup', handleMouseUp);
    return () => window.removeEventListener('mouseup', handleMouseUp);
  }, [dragging, canDrag, dragPosition, lastMousePosition]);

  useEffect(() => {
    if (!dragging) {
      return;
    }

    const handleMouseMove = (event: MouseEvent) => {
      if (!canDrag || !lastMousePosition) {
        return;
      }
      const newPosition = {
        x:
          dragPosition.x -
          (lastMousePosition.x - event.screenX) / props.zoom,
        y:
          dragPosition.y -
          (lastMousePosition.y - event.screenY) / props.zoom,
      };
      const dragStart = dragStartMousePosition.current;
      if (
        dragStart &&
        (Math.abs(event.screenX - dragStart.x) > 2 ||
          Math.abs(event.screenY - dragStart.y) > 2)
      ) {
        didDrag.current = true;
      }
      setDragPosition(newPosition);
      setLastMousePosition({ x: event.screenX, y: event.screenY });
      props.onMoving(evidence, newPosition);
    };

    window.addEventListener('mousemove', handleMouseMove);
    return () => window.removeEventListener('mousemove', handleMouseMove);
  }, [dragging, canDrag, dragPosition, lastMousePosition]);

  return (
    <Box
      className={dragging && 'Evidence--dragging'}
      position="absolute"
      left={`${dragPosition.x}px`}
      top={`${dragPosition.y}px`}
      onMouseDown={handleMouseDown}
      onMouseUp={(event) => {
        if (!props.isConnecting) {
          return;
        }
        event.stopPropagation();
        didDrag.current = true;
        props.onPinMouseUp(evidence);
        window.setTimeout(() => {
          didDrag.current = false;
        }, 0);
      }}
      style={{
        transform: dragging ? undefined : `rotate(${randomRotation}deg)`,
        zIndex: 1,
      }}
    >
      <Box
        className={`Evidence__Box Evidence__Box--${evidence.type}`}
      >
        <Flex justify="space-between" mt={0.5} align="center">
          <Flex.Item>
            <Pin
              evidence={evidence}
              isConnecting={props.isConnecting}
              onStartConnecting={(selectedEvidence, mousePosition) => {
                setCanDrag(false);
                props.onPinStartConnecting(
                  selectedEvidence,
                  mousePosition,
                );
              }}
              onConnected={(selectedEvidence) => {
                setCanDrag(true);
                props.onPinConnected(selectedEvidence);
              }}
              onPinMouseUp={(selectedEvidence) => {
                setCanDrag(true);
                props.onPinMouseUp(selectedEvidence);
              }}
            />
          </Flex.Item>
          <Flex.Item grow textAlign="center">
            <Box className="Evidence__Box__TextBox title">
              <b>{evidence.name}</b>
            </Box>
          </Flex.Item>
          <Flex.Item>
            <Button
              icon="pen"
              iconColor="black"
              color="transparent"
              tooltip="Edit card"
              onClick={(event) => {
                event.stopPropagation();
                act('edit_evidence', { evidence_ref: evidence.ref });
              }}
              onMouseDown={(event) => event.stopPropagation()}
            />
            <Button
              iconColor="red"
              icon="trash"
              color="transparent"
              onClick={(event) => {
                event.stopPropagation();
                props.onEvidenceRemoved(evidence);
                act('remove_evidence', { evidence_ref: evidence.ref });
              }}
              onMouseDown={(event) => {
                event.stopPropagation();
                setCanDrag(false);
              }}
            />
          </Flex.Item>
        </Flex>
        <Box
          onClick={(event) => {
            event.stopPropagation();
            if (didDrag.current) {
              didDrag.current = false;
              return;
            }
            if (evidence.type === 'photo' || evidence.type === 'paper') {
              act('look_evidence', {
                case_ref: caseRef,
                evidence_ref: evidence.ref,
              });
            }
          }}
        >
          {evidence.type === 'photo' ? (
            <img className="Evidence__Icon" src={evidence.photo_url} />
          ) : evidence.type === 'item' ? (
            <img
              className="Evidence__ItemIcon"
              src={`data:image/png;base64,${evidence.icon_url}`}
            />
          ) : (
            evidence.type === 'paper' && (
              <div dangerouslySetInnerHTML={{ __html: evidence.text || '' }} />
            )
          )}
        </Box>
        {!!evidence.description && (
          <Box className="Evidence__Box__TextBox">
            {evidence.description}
          </Box>
        )}
      </Box>
    </Box>
  );
}
