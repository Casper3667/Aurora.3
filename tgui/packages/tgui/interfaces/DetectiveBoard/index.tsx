import { useEffect, useState } from 'react';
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
};

type MovingConnection = {
  end: 'from' | 'to';
  connection: Connection;
};

const PIN_OFFSET = 15;
const HEADER_OFFSET = 60;

const pinPosition = (position: Coordinates): Coordinates => ({
  x: position.x + PIN_OFFSET,
  y: position.y + PIN_OFFSET,
});

const evidencePinPosition = (evidence: DataEvidence) =>
  pinPosition({ x: evidence.x, y: evidence.y });

export function DetectiveBoard() {
  const { act, data } = useBackend<Data>();
  const { cases, current_case } = data;
  const activeCase = cases[current_case - 1];
  const [connectingEvidence, setConnectingEvidence] =
    useState<DataEvidence | null>(null);
  const [movingConnections, setMovingConnections] = useState<
    MovingConnection[] | null
  >(null);
  const [pendingConnection, setPendingConnection] =
    useState<Connection | null>(null);
  const [connections, setConnections] = useState<Connection[]>(
    activeCase?.connections || [],
  );

  useEffect(() => {
    setConnections(activeCase?.connections || []);
    setConnectingEvidence(null);
    setMovingConnections(null);
    setPendingConnection(null);
  }, [current_case]);

  useEffect(() => {
    if (!connectingEvidence) {
      return;
    }

    const handleMouseMove = (event: MouseEvent) => {
      setPendingConnection({
        color: 'red',
        from: evidencePinPosition(connectingEvidence),
        to: { x: event.clientX, y: event.clientY - HEADER_OFFSET },
      });
    };
    window.addEventListener('mousemove', handleMouseMove);
    return () => {
      window.removeEventListener('mousemove', handleMouseMove);
    };
  }, [connectingEvidence]);

  const startConnecting = (
    evidence: DataEvidence,
    mousePosition: Coordinates,
  ) => {
    setConnectingEvidence(evidence);
    setPendingConnection({
      color: 'red',
      from: evidencePinPosition(evidence),
      to: {
        x: mousePosition.x,
        y: mousePosition.y - HEADER_OFFSET,
      },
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
        color: 'red',
        from: evidencePinPosition(connectingEvidence),
        to: evidencePinPosition(target),
      },
    ]);
    act('add_connection', {
      from_ref: connectingEvidence.ref,
      to_ref: target.ref,
    });
    setPendingConnection(null);
    setConnectingEvidence(null);
  };

  const removeEvidence = (evidence: DataEvidence) => {
    const pin = evidencePinPosition(evidence);
    setConnections((oldConnections) =>
      oldConnections.filter(
        (connection) =>
          !(
            (connection.from.x === pin.x && connection.from.y === pin.y) ||
            (connection.to.x === pin.x && connection.to.y === pin.y)
          ),
      ),
    );
  };

  const startMoving = (evidence: DataEvidence) => {
    const pin = evidencePinPosition(evidence);
    const attached: MovingConnection[] = [];
    setConnections((oldConnections) =>
      oldConnections.filter((connection) => {
        if (connection.from.x === pin.x && connection.from.y === pin.y) {
          attached.push({ end: 'from', connection });
          return false;
        }
        if (connection.to.x === pin.x && connection.to.y === pin.y) {
          attached.push({ end: 'to', connection });
          return false;
        }
        return true;
      }),
    );
    setMovingConnections(attached);
  };

  const moveEvidence = (_evidence: DataEvidence, position: Coordinates) => {
    setMovingConnections((oldConnections) =>
      oldConnections?.map((movingConnection) => ({
        ...movingConnection,
        connection: {
          ...movingConnection.connection,
          [movingConnection.end]: pinPosition(position),
        },
      })) || null,
    );
  };

  const stopMoving = () => {
    if (movingConnections) {
      setConnections((oldConnections) => [
        ...oldConnections,
        ...movingConnections.map(({ connection }) => connection),
      ]);
    }
    setMovingConnections(null);
  };

  return (
    <Window width={1200} height={800}>
      <Window.Content>
        {cases.length ? (
          <>
            <BoardTabs />
            <Box
              className="Board__Content"
              onMouseDown={(event) => {
                if (event.target === event.currentTarget) {
                  setPendingConnection(null);
                  setConnectingEvidence(null);
                }
              }}
            >
              {movingConnections && (
                <Connections
                  lineWidth={5}
                  connections={movingConnections.map(
                    ({ connection }) => connection,
                  )}
                  zLayer={1}
                />
              )}
              {pendingConnection && (
                <Connections
                  lineWidth={5}
                  connections={[pendingConnection]}
                  zLayer={1}
                />
              )}
              <Connections lineWidth={5} connections={connections} zLayer={1} />
              {activeCase?.evidences.map((evidence) => (
                <Evidence
                  key={evidence.ref}
                  evidence={evidence}
                  caseRef={activeCase.ref}
                  isConnecting={!!connectingEvidence}
                  onEvidenceRemoved={removeEvidence}
                  onMoving={moveEvidence}
                  onPinConnected={() => undefined}
                  onPinMouseUp={finishConnecting}
                  onPinStartConnecting={startConnecting}
                  onStartMoving={startMoving}
                  onStopMoving={stopMoving}
                />
              ))}
            </Box>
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
