import { useEffect, useRef, useState } from 'react';
import { Box, Button, Icon, Stack } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { Window } from '../../layouts';
import {
  type Connection,
  Connections,
  type Coordinates,
} from '../common/Connections';
import { BoardTabs } from './BoardTabs';
import { BoardRegion } from './BoardRegion';
import { Evidence } from './Evidence';
import { SectionLabel } from './SectionLabel';
import type { DataCase, DataEvidence } from './types';

type Data = {
  cases: DataCase[];
  current_case: number;
  string_colors: string[];
  board_colors: string[];
};

const PIN_OFFSET = 15;
const BOARD_WIDTH = 1600;
const BOARD_HEIGHT = 1200;

const pinPosition = (position: Coordinates): Coordinates => ({
  x: position.x + PIN_OFFSET,
  y: position.y + PIN_OFFSET,
});

const evidencePinPosition = (evidence: DataEvidence) =>
  pinPosition({ x: evidence.x, y: evidence.y });

export function DetectiveBoard() {
  const { act, data, suspended } = useBackend<Data>();
  const { cases, current_case, string_colors = ['red'] } = data;
  const activeCase = cases[current_case - 1];
  const viewportRef = useRef<HTMLDivElement | null>(null);
  const surfaceRef = useRef<HTMLDivElement | null>(null);
  const panStart = useRef<{
    mouseX: number;
    mouseY: number;
    scrollLeft: number;
    scrollTop: number;
  } | null>(null);
  const [isPanning, setIsPanning] = useState(false);
  const [zoom, setZoom] = useState(1);
  const [stringColor, setStringColor] = useState('red');
  const [selectedEvidenceRefs, setSelectedEvidenceRefs] = useState<string[]>([]);
  const [connectingEvidence, setConnectingEvidence] =
    useState<DataEvidence | null>(null);
  const [pendingConnection, setPendingConnection] =
    useState<Connection | null>(null);
  const [connections, setConnections] = useState<Connection[]>(
    activeCase?.connections || [],
  );

  useEffect(() => {
    setConnections(activeCase?.connections || []);
    setConnectingEvidence(null);
    setPendingConnection(null);
    setSelectedEvidenceRefs([]);
  }, [current_case]);

  useEffect(() => {
    if (suspended) {
      return;
    }
    const centerTimer = window.setTimeout(() => {
      const viewport = viewportRef.current;
      const scaledSurface = surfaceRef.current?.parentElement;
      if (!viewport || !scaledSurface) {
        return;
      }
      viewport.scrollLeft = Math.max(
        0,
        (scaledSurface.offsetWidth - viewport.clientWidth) / 2,
      );
      viewport.scrollTop = Math.max(
        0,
        (scaledSurface.offsetHeight - viewport.clientHeight) / 2,
      );
    }, 0);
    return () => window.clearTimeout(centerTimer);
  }, [current_case, suspended]);

  useEffect(() => {
    setConnections(activeCase?.connections || []);
  }, [activeCase?.connections]);

  useEffect(() => {
    if (!isPanning) {
      return;
    }
    const handleMouseMove = (event: MouseEvent) => {
      const viewport = viewportRef.current;
      const start = panStart.current;
      if (!viewport || !start) {
        return;
      }
      viewport.scrollLeft = start.scrollLeft - (event.clientX - start.mouseX);
      viewport.scrollTop = start.scrollTop - (event.clientY - start.mouseY);
    };
    const handleMouseUp = () => {
      panStart.current = null;
      setIsPanning(false);
    };
    window.addEventListener('mousemove', handleMouseMove);
    window.addEventListener('mouseup', handleMouseUp);
    return () => {
      window.removeEventListener('mousemove', handleMouseMove);
      window.removeEventListener('mouseup', handleMouseUp);
    };
  }, [isPanning]);

  useEffect(() => {
    if (!connectingEvidence) {
      return;
    }

    const handleMouseMove = (event: MouseEvent) => {
      const surface = surfaceRef.current;
      if (!surface) {
        return;
      }
      const bounds = surface.getBoundingClientRect();
      setPendingConnection({
        color: stringColor,
        from: evidencePinPosition(connectingEvidence),
        to: {
          x: (event.clientX - bounds.left) / zoom,
          y: (event.clientY - bounds.top) / zoom,
        },
      });
    };
    window.addEventListener('mousemove', handleMouseMove);
    return () => {
      window.removeEventListener('mousemove', handleMouseMove);
    };
  }, [connectingEvidence, stringColor, zoom]);

  const startConnecting = (
    evidence: DataEvidence,
    _mousePosition: Coordinates,
  ) => {
    setConnectingEvidence(evidence);
    setPendingConnection({
      color: stringColor,
      from: evidencePinPosition(evidence),
      to: evidencePinPosition(evidence),
    });
  };

  const finishConnecting = (target: DataEvidence) => {
    if (
      !connectingEvidence ||
      connectingEvidence.ref === target.ref ||
      connectingEvidence.connections.includes(target.ref)
    ) {
      return;
    }

    setConnections((oldConnections) => [
      ...oldConnections,
      {
        color: stringColor,
        from: evidencePinPosition(connectingEvidence),
        to: evidencePinPosition(target),
        from_ref: connectingEvidence.ref,
        to_ref: target.ref,
      },
    ]);
    act('add_connection', {
      from_ref: connectingEvidence.ref,
      to_ref: target.ref,
      color: stringColor,
    });
    setPendingConnection(null);
    setConnectingEvidence(null);
  };

  const removeEvidence = (evidence: DataEvidence) => {
    const pin = evidencePinPosition(evidence);
    setConnections((oldConnections) =>
      oldConnections.filter(
        (connection) =>
          connection.from_ref !== evidence.ref &&
          connection.to_ref !== evidence.ref &&
          !(
            (connection.from.x === pin.x && connection.from.y === pin.y) ||
            (connection.to.x === pin.x && connection.to.y === pin.y)
          ),
      ),
    );
  };

  const removeConnection = (connection: Connection) => {
    if (!connection.from_ref || !connection.to_ref) {
      return;
    }
    setConnections((oldConnections) =>
      oldConnections.filter((oldConnection) => oldConnection !== connection),
    );
    act('remove_connection', {
      from_ref: connection.from_ref,
      to_ref: connection.to_ref,
    });
  };

  const editConnectionLabel = (connection: Connection) => {
    if (!connection.from_ref || !connection.to_ref) {
      return;
    }
    act('edit_connection_label', {
      from_ref: connection.from_ref,
      to_ref: connection.to_ref,
    });
  };

  const toggleEvidenceSelected = (evidence: DataEvidence) => {
    const relatedRefs = evidence.group_id && activeCase
      ? activeCase.evidences
          .filter((entry) => entry.group_id === evidence.group_id)
          .map((entry) => entry.ref)
      : [evidence.ref];
    setSelectedEvidenceRefs((oldRefs) => {
      const shouldRemove = relatedRefs.every((ref) => oldRefs.includes(ref));
      if (shouldRemove) {
        return oldRefs.filter((ref) => !relatedRefs.includes(ref));
      }
      return [...new Set([...oldRefs, ...relatedRefs])];
    });
  };

  const selectedEvidence =
    activeCase?.evidences.filter((evidence) =>
      selectedEvidenceRefs.includes(evidence.ref),
    ) || [];

  const moveEvidence = (evidence: DataEvidence, position: Coordinates) => {
    const oldPin = evidencePinPosition(evidence);
    const newPin = pinPosition(position);
    setConnections((oldConnections) =>
      oldConnections.map((connection) => {
        const movesFrom =
          connection.from_ref === evidence.ref ||
          (!connection.from_ref &&
            connection.from.x === oldPin.x &&
            connection.from.y === oldPin.y);
        const movesTo =
          connection.to_ref === evidence.ref ||
          (!connection.to_ref &&
            connection.to.x === oldPin.x &&
            connection.to.y === oldPin.y);
        if (!movesFrom && !movesTo) {
          return connection;
        }
        return {
          ...connection,
          from: movesFrom ? newPin : connection.from,
          to: movesTo ? newPin : connection.to,
        };
      }),
    );
  };

  const getVisibleCenter = () => {
    const viewport = viewportRef.current;
    if (!viewport) {
      return {};
    }
    return {
      x: (viewport.scrollLeft + viewport.clientWidth / 2) / zoom - 120,
      y: (viewport.scrollTop + viewport.clientHeight / 2) / zoom - 100,
    };
  };

  return (
    <Window width={1200} height={800}>
      <Window.Content>
        {cases.length ? (
          <>
            <Box className="Board__Header">
              <BoardTabs />
              <Box className="Board__Controls">
                <Button
                  icon="sticky-note"
                  tooltip="Add a freeform note"
                  onClick={() => act('add_note', getVisibleCenter())}
                />
                <Button
                  icon="camera"
                  tooltip="Add the held item as a snapshot card"
                  onClick={() => act('add_held_evidence', getVisibleCenter())}
                />
                <Button
                  icon="square"
                  tooltip="Add a colored region"
                  onClick={() => {
                    const center = getVisibleCenter();
                    act('add_region', {
                      x: typeof center.x === 'number' ? center.x - 80 : undefined,
                      y: typeof center.y === 'number' ? center.y - 30 : undefined,
                    });
                  }}
                />
                <Button
                  icon="heading"
                  tooltip="Add a section heading"
                  onClick={() => act('add_section_label', getVisibleCenter())}
                />
                {selectedEvidence.length >= 1 && (
                  <Button
                    icon="unlink"
                    tooltip="Ungroup selected evidence"
                    onClick={() =>
                      act('ungroup_evidence', {
                        evidence_refs: selectedEvidenceRefs.join(','),
                      })
                    }
                  />
                )}
                {selectedEvidence.length >= 2 && (
                  <Button
                    icon="object-group"
                    tooltip="Group selected evidence"
                    onClick={() =>
                      act('group_evidence', {
                        evidence_refs: selectedEvidenceRefs.join(','),
                      })
                    }
                  />
                )}
                <Box className="Board__StringColors">
                  {string_colors.map((color) => (
                    <Button
                      key={color}
                      className="Board__ColorButton"
                      color={color}
                      icon={color === stringColor ? 'check' : undefined}
                      tooltip={`${color} string`}
                      onClick={() => setStringColor(color)}
                    >
                      {color === stringColor ? undefined : '\u00a0'}
                    </Button>
                  ))}
                </Box>
                <Button
                  icon="minus"
                  tooltip="Zoom out"
                  disabled={zoom <= 0.5}
                  onClick={() => setZoom((oldZoom) => Math.max(0.5, oldZoom - 0.25))}
                />
                <Button
                  tooltip="Reset zoom"
                  onClick={() => setZoom(1)}
                >
                  {Math.round(zoom * 100)}%
                </Button>
                <Button
                  icon="plus"
                  tooltip="Zoom in"
                  disabled={zoom >= 1.5}
                  onClick={() => setZoom((oldZoom) => Math.min(1.5, oldZoom + 0.25))}
                />
              </Box>
            </Box>
            <div
              ref={viewportRef}
              className={`Board__Viewport${isPanning ? ' Board__Viewport--panning' : ''}`}
            >
              <div
                className="Board__ScaledSurface"
                style={{
                  width: `${BOARD_WIDTH * zoom}px`,
                  height: `${BOARD_HEIGHT * zoom}px`,
                }}
              >
                <div
                  ref={surfaceRef}
                  className="Board__Content"
                  style={{
                    width: `${BOARD_WIDTH}px`,
                    height: `${BOARD_HEIGHT}px`,
                    transform: `scale(${zoom})`,
                    transformOrigin: 'top left',
                  }}
                  onMouseDown={(event) => {
                    if (event.target !== event.currentTarget) {
                      return;
                    }
                    setPendingConnection(null);
                    setConnectingEvidence(null);
                    const viewport = viewportRef.current;
                    if (!viewport) {
                      return;
                    }
                    panStart.current = {
                      mouseX: event.clientX,
                      mouseY: event.clientY,
                      scrollLeft: viewport.scrollLeft,
                      scrollTop: viewport.scrollTop,
                    };
                    setIsPanning(true);
                    event.preventDefault();
                  }}
                >
              {activeCase?.regions.map((region) => (
                <BoardRegion key={region.ref} region={region} zoom={zoom} />
              ))}
              {activeCase?.labels.map((label) => (
                <SectionLabel key={label.ref} label={label} zoom={zoom} />
              ))}
              {pendingConnection && (
                <Connections
                  lineWidth={5}
                  connections={[pendingConnection]}
                  zLayer={3}
                />
              )}
              <Connections
                lineWidth={5}
                connections={connections}
                zLayer={3}
                onConnectionClick={removeConnection}
                onConnectionLabelClick={editConnectionLabel}
              />
              {activeCase?.evidences.map((evidence) => (
                <Evidence
                  key={evidence.ref}
                  evidence={evidence}
                  caseRef={activeCase.ref}
                  isConnecting={!!connectingEvidence}
                  zoom={zoom}
                  selected={selectedEvidenceRefs.includes(evidence.ref)}
                  onToggleSelected={toggleEvidenceSelected}
                  onEvidenceRemoved={removeEvidence}
                  onMoving={moveEvidence}
                  onPinConnected={() => undefined}
                  onPinMouseUp={finishConnecting}
                  onPinStartConnecting={startConnecting}
                />
              ))}
                </div>
              </div>
            </div>
          </>
        ) : (
          <Stack fill vertical align="center" justify="center">
            <Stack.Item>
              <Icon color="average" name="search" size={15} />
            </Stack.Item>
            <Stack.Item>
              <Box color="red" fontSize="18px" bold mt={5}>
                This caseboard has no cases.
              </Box>
            </Stack.Item>
            <Stack.Item>
              <Button icon="plus" onClick={() => act('add_case')}>
                Create case
              </Button>
            </Stack.Item>
          </Stack>
        )}
      </Window.Content>
    </Window>
  );
}
