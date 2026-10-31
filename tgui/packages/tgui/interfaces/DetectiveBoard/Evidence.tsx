import {
  type CSSProperties,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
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
  previewOnly: boolean;
  isBoardPanGesture: () => boolean;
  selected: boolean;
  onToggleSelected: EvidenceFn;
  onHoverChange: (evidence: DataEvidence, hovered: boolean) => void;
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
  const [actionsOpen, setActionsOpen] = useState(false);
  const [dragPosition, setDragPosition] = useState<Coordinates>({
    x: evidence.x,
    y: evidence.y,
  });
  const [lastMousePosition, setLastMousePosition] =
    useState<Coordinates | null>(null);
  const didDrag = useRef(false);
  const dragStartMousePosition = useRef<Coordinates | null>(null);
  const randomRotation = useMemo(() => Math.random() * 2 - 1, []);

  useEffect(() => {
    if (!dragging) {
      setDragPosition({ x: evidence.x, y: evidence.y });
    }
  }, [evidence.x, evidence.y, dragging]);

  useEffect(() => {
    if (!actionsOpen) {
      return;
    }
    const closeActions = () => setActionsOpen(false);
    window.addEventListener('mousedown', closeActions);
    return () => window.removeEventListener('mousedown', closeActions);
  }, [actionsOpen]);

  useEffect(() => {
    if (!props.previewOnly) {
      return;
    }
    setDragging(false);
    setCanDrag(true);
    setActionsOpen(false);
    setLastMousePosition(null);
    didDrag.current = false;
    dragStartMousePosition.current = null;
  }, [props.previewOnly]);

  const handleMouseDown = (event: React.MouseEvent<HTMLDivElement>) => {
    if (props.previewOnly) {
      return;
    }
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
      className={`${dragging ? 'Evidence--dragging' : ''}${props.selected ? ' Evidence--selected' : ''}`}
      position="absolute"
      left={`${dragPosition.x}px`}
      top={`${dragPosition.y}px`}
      onMouseEnter={() => props.onHoverChange(evidence, true)}
      onMouseLeave={() => props.onHoverChange(evidence, false)}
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
        zIndex: actionsOpen ? 50 : undefined,
      }}
    >
      <div
        className={`Evidence__PinLayer${props.previewOnly ? ' Evidence__PinLayer--preview' : ''}`}
      >
        <Pin
          evidence={evidence}
          isConnecting={props.isConnecting}
          onStartConnecting={(selectedEvidence, mousePosition) => {
            setCanDrag(false);
            props.onPinStartConnecting(selectedEvidence, mousePosition);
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
      </div>
      <Box
        className={`Evidence__Box Evidence__Box--${evidence.type} Evidence__Box--color-${evidence.card_color}`}
        style={
          {
            '--evidence-rotation': dragging
              ? '0deg'
              : `${randomRotation}deg`,
          } as CSSProperties
        }
      >
        <Flex justify="space-between" mt={0.5} align="center">
          <Flex.Item>
            <div className="Evidence__PinSpacer" />
            {!props.previewOnly && (
              <Button
                icon={props.selected ? 'check-square-o' : 'square-o'}
                iconColor="black"
                color="transparent"
                tooltip={props.selected ? 'Deselect evidence' : 'Select evidence'}
                onClick={(event) => {
                  event.stopPropagation();
                  props.onToggleSelected(evidence);
                }}
                onMouseDown={(event) => event.stopPropagation()}
              />
            )}
          </Flex.Item>
          <Flex.Item grow textAlign="center">
            <Box className="Evidence__Box__TextBox title">
              <b>{evidence.name}</b>
            </Box>
          </Flex.Item>
          <Flex.Item className="Evidence__Actions">
            {!props.previewOnly && (
              <Button
                icon="ellipsis-v"
                iconColor="black"
                color="transparent"
                tooltip="Evidence actions"
                onClick={(event) => {
                  event.stopPropagation();
                  setActionsOpen((open) => !open);
                }}
                onMouseDown={(event) => event.stopPropagation()}
              />
            )}
            {!props.previewOnly && actionsOpen && (
              <div
                className="Evidence__ActionsMenu"
                onMouseDown={(event) => event.stopPropagation()}
              >
                <Button
                  fluid
                  icon="pen"
                  iconColor="black"
                  color="transparent"
                  onClick={(event) => {
                    event.stopPropagation();
                    setActionsOpen(false);
                    act('edit_evidence', { evidence_ref: evidence.ref });
                  }}
                >
                  Edit card
                </Button>
                <Button
                  fluid
                  icon="palette"
                  iconColor="black"
                  color="transparent"
                  onClick={(event) => {
                    event.stopPropagation();
                    setActionsOpen(false);
                    act('edit_evidence_color', { evidence_ref: evidence.ref });
                  }}
                >
                  Change color
                </Button>
                <Button
                  fluid
                  icon="tag"
                  iconColor="black"
                  color="transparent"
                  onClick={(event) => {
                    event.stopPropagation();
                    setActionsOpen(false);
                    act('edit_evidence_tag', { evidence_ref: evidence.ref });
                  }}
                >
                  Edit tag
                </Button>
                <Button
                  fluid
                  icon="trash"
                  iconColor="red"
                  color="transparent"
                  onClick={(event) => {
                    event.stopPropagation();
                    setActionsOpen(false);
                    props.onEvidenceRemoved(evidence);
                    act('remove_evidence', { evidence_ref: evidence.ref });
                  }}
                >
                  Remove evidence
                </Button>
              </div>
            )}
          </Flex.Item>
        </Flex>
        {(!!evidence.tag || !!evidence.group_id) && (
          <Flex className="Evidence__Tags" justify="center">
            {!!evidence.tag && <span className="Evidence__Tag">{evidence.tag}</span>}
            {!!evidence.group_id && (
              <span className="Evidence__Tag Evidence__Tag--group">grouped</span>
            )}
          </Flex>
        )}
        <Box
          onClick={(event) => {
            event.stopPropagation();
            if (props.previewOnly && props.isBoardPanGesture()) {
              return;
            }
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
