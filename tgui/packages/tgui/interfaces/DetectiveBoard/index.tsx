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
import { Evidence } from './Evidence';
import type { DataCase, DataEvidence } from './types';

type Data = {
  cases: DataCase[];
  current_case: number;
  string_colors: string[];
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
  const { act, data } = useBackend<Data>();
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
    window.setTimeout(() => {
      const viewport = viewportRef.current;
      if (!viewport) {
        return;
      }
      viewport.scrollLeft = Math.max(
        0,
        (viewport.scrollWidth - viewport.clientWidth) / 2,
      );
      viewport.scrollTop = Math.max(
        0,
        (viewport.scrollHeight - viewport.clientHeight) / 2,
      );
    }, 0);
  }, [current_case]);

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
              {pendingConnection && (
                <Connections
                  lineWidth={5}
                  connections={[pendingConnection]}
                  zLayer={1}
                />
              )}
              <Connections
                lineWidth={5}
                connections={connections}
                zLayer={1}
                onConnectionClick={removeConnection}
              />
              {activeCase?.evidences.map((evidence) => (
                <Evidence
                  key={evidence.ref}
                  evidence={evidence}
                  caseRef={activeCase.ref}
                  isConnecting={!!connectingEvidence}
                  zoom={zoom}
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
