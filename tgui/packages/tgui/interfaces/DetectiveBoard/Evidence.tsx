import {
  type CSSProperties,
  memo,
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
  onPinMouseUp: EvidenceFn;
  onPinStartConnecting: (evidence: DataEvidence, mousePos: Coordinates) => void;
};

export const Evidence = memo(function Evidence(props: Props) {
  const { act } = useBackend();
  const { evidence, caseRef } = props;
  const ruledOut = !!evidence.ruled_out;
  const [dragging, setDragging] = useState(false);
  const [actionsOpen, setActionsOpen] = useState(false);
  const [dragPosition, setDragPosition] = useState<Coordinates>({
    x: evidence.x,
    y: evidence.y,
  });
  const didDrag = useRef(false);
  const dragStart = useRef<{
    mouseX: number;
    mouseY: number;
    x: number;
    y: number;
  } | null>(null);
  const positionRef = useRef(dragPosition);
  const onMovingRef = useRef(props.onMoving);
  onMovingRef.current = props.onMoving;
  const randomRotation = useMemo(() => Math.random() * 2 - 1, []);

  // Only reconcile when server coordinates change. Ending a drag must not
  // restore the pre-drag coordinates while the move request is in flight.
  useEffect(() => {
    if (!dragStart.current) {
      const position = { x: evidence.x, y: evidence.y };
      positionRef.current = position;
      setDragPosition(position);
    }
  }, [evidence.x, evidence.y]);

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
    setActionsOpen(false);
    didDrag.current = false;
    dragStart.current = null;
  }, [props.previewOnly]);

  const handleMouseDown = (event: React.MouseEvent<HTMLDivElement>) => {
    if (props.previewOnly || event.button !== 0) {
      return;
    }
    event.stopPropagation();
    if (props.isConnecting) {
      return;
    }
    // Prevent native image/text dragging from swallowing our mouse events.
    event.preventDefault();
    didDrag.current = false;
    dragStart.current = {
      mouseX: event.clientX,
      mouseY: event.clientY,
      ...positionRef.current,
    };
    setDragging(true);
  };

  useEffect(() => {
    if (!dragging) {
      return;
    }
    let frame: number | null = null;
    const updatePosition = (event: MouseEvent) => {
      const start = dragStart.current;
      if (!start) {
        return;
      }
      const dx = event.clientX - start.mouseX;
      const dy = event.clientY - start.mouseY;
      if (Math.abs(dx) > 2 || Math.abs(dy) > 2) {
        didDrag.current = true;
      }
      if (!didDrag.current) {
        return;
      }
      positionRef.current = {
        x: Math.max(0, Math.min(2600, start.x + dx / props.zoom)),
        y: Math.max(0, Math.min(2000, start.y + dy / props.zoom)),
      };
    };
    const renderPosition = () => {
      frame = null;
      setDragPosition(positionRef.current);
      onMovingRef.current(evidence, positionRef.current);
    };
    const handleMouseMove = (event: MouseEvent) => {
      updatePosition(event);
      if (didDrag.current && frame === null) {
        frame = window.requestAnimationFrame(renderPosition);
      }
    };
    const handleMouseUp = (event: MouseEvent) => {
      if (event.button !== 0) {
        return;
      }
      updatePosition(event);
      if (frame !== null) {
        window.cancelAnimationFrame(frame);
        frame = null;
      }
      if (didDrag.current) {
        renderPosition();
        act('set_evidence_coords', {
          evidence_ref: evidence.ref,
          case_ref: caseRef,
          rel_x: positionRef.current.x,
          rel_y: positionRef.current.y,
        });
      }
      dragStart.current = null;
      setDragging(false);
      // Suppress the click following mouseup, so dropping a paper does not open it.
      window.setTimeout(() => {
        didDrag.current = false;
      }, 0);
    };
    const handleBlur = () => {
      if (frame !== null) {
        window.cancelAnimationFrame(frame);
      }
      dragStart.current = null;
      positionRef.current = { x: evidence.x, y: evidence.y };
      renderPosition();
      setDragging(false);
      didDrag.current = false;
    };
    window.addEventListener('mousemove', handleMouseMove, true);
    window.addEventListener('mouseup', handleMouseUp, true);
    window.addEventListener('blur', handleBlur);
    return () => {
      if (frame !== null) {
        window.cancelAnimationFrame(frame);
      }
      window.removeEventListener('mousemove', handleMouseMove, true);
      window.removeEventListener('mouseup', handleMouseUp, true);
      window.removeEventListener('blur', handleBlur);
    };
  }, [dragging, props.zoom, caseRef, evidence.ref, act]);

  return (
    <Box
      className={`${dragging ? 'Evidence--dragging' : ''}${props.selected ? ' Evidence--selected' : ''}`}
      position="absolute"
      left={`${dragPosition.x}px`}
      top={`${dragPosition.y}px`}
      onMouseEnter={() => props.onHoverChange(evidence, true)}
      onMouseLeave={() => props.onHoverChange(evidence, false)}
      onMouseDown={handleMouseDown}
      onDragStart={(event) => event.preventDefault()}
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
        zIndex: dragging ? 100 : actionsOpen ? 50 : undefined,
      }}
    >
      <div
        className={`Evidence__PinLayer${props.previewOnly ? ' Evidence__PinLayer--preview' : ''}`}
      >
        <Pin
          evidence={evidence}
          isConnecting={props.isConnecting}
          onStartConnecting={props.onPinStartConnecting}
          onPinMouseUp={props.onPinMouseUp}
        />
      </div>
      <Box
        className={`Evidence__Box Evidence__Box--${evidence.type} Evidence__Box--color-${evidence.card_color}${ruledOut ? ' Evidence__Box--ruled-out' : ''}`}
        style={
          {
            '--evidence-rotation': dragging ? '0deg' : `${randomRotation}deg`,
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
                tooltip={
                  props.selected ? 'Deselect evidence' : 'Select evidence'
                }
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
                  icon={ruledOut ? 'undo' : 'ban'}
                  iconColor="black"
                  color="transparent"
                  onClick={(event) => {
                    event.stopPropagation();
                    setActionsOpen(false);
                    act('toggle_evidence_ruled_out', {
                      case_ref: caseRef,
                      evidence_ref: evidence.ref,
                    });
                  }}
                >
                  {ruledOut ? 'Restore evidence' : 'Rule out evidence'}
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
        {(!!evidence.tag || !!evidence.group_id || ruledOut) && (
          <Flex className="Evidence__Tags" justify="center">
            {ruledOut && (
              <span className="Evidence__Tag Evidence__Tag--ruled-out">
                Ruled out
              </span>
            )}
            {!!evidence.tag && (
              <span className="Evidence__Tag">{evidence.tag}</span>
            )}
            {!!evidence.group_id && (
              <span className="Evidence__Tag Evidence__Tag--group">
                grouped
              </span>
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
            <img
              draggable={false}
              className="Evidence__Icon"
              src={evidence.photo_url}
            />
          ) : evidence.type === 'item' ? (
            <img
              draggable={false}
              className="Evidence__ItemIcon"
              src={`data:image/png;base64,${evidence.icon_url}`}
            />
          ) : (
            evidence.type === 'paper' && (
              <div
                className={`Evidence__Paper${evidence.paper_collapsed ? ' Evidence__Paper--collapsed' : ''}`}
                dangerouslySetInnerHTML={{ __html: evidence.text || '' }}
              />
            )
          )}
        </Box>
        {evidence.type === 'paper' && !props.previewOnly && (
          <Button
            fluid
            icon={evidence.paper_collapsed ? 'expand' : 'compress'}
            color="transparent"
            iconColor="black"
            onMouseDown={(event) => event.stopPropagation()}
            onClick={(event) => {
              event.stopPropagation();
              act('toggle_paper_collapsed', {
                case_ref: caseRef,
                evidence_ref: evidence.ref,
              });
            }}
          >
            {evidence.paper_collapsed ? 'Show full paper' : 'Collapse paper'}
          </Button>
        )}
        {!!evidence.description && (
          <Box className="Evidence__Box__TextBox">{evidence.description}</Box>
        )}
      </Box>
    </Box>
  );
});
