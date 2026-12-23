import { classes } from 'tgui-core/react';

import { CSS_COLORS } from '../../constants';

const SVG_CURVE_INTENSITY = 64;

export enum ConnectionStyle {
  STRAIGHT = 'straight',
  CURVE = 'curve',
  SUBWAY = 'subway',
  SUBWAY_SHARP = 'subway sharp',
}

export type Coordinates = {
  x: number;
  y: number;
};

export type Connection = {
  // X, Y starting and ending points.
  from: Coordinates;
  to: Coordinates;
  // Defaults to blue; supports a shared color class or a CSS color value.
  color?: string;
  // Defaults to a curve unless the caller specifies a different default.
  style?: ConnectionStyle;
  // Source element, used by the plane debugger.
  ref?: string;
  // Groups angled connections, spacing their corners apart.
  index?: number;
  from_ref?: string;
  to_ref?: string;
  label?: string;
};

type Props = {
  connections: Connection[];
  zLayer?: number;
  lineWidth?: number;
  opacity?: number;
  defaultStyle?: ConnectionStyle;
  onConnectionClick?: (connection: Connection) => void;
  onConnectionLabelClick?: (connection: Connection) => void;
};

export function Connections(props: Props) {
  const {
    connections,
    zLayer = -1,
    lineWidth = 2,
    opacity = 1,
    defaultStyle = ConnectionStyle.CURVE,
    onConnectionClick,
    onConnectionLabelClick,
  } = props;

  const isColorClass = (color?: string) =>
    typeof color === 'string' && CSS_COLORS.includes(color as any);

  return (
    <svg
      width="100%"
      height="100%"
      style={{
        position: 'absolute',
        pointerEvents: 'none',
        zIndex: zLayer,
        overflow: 'visible',
        opacity,
        transition: 'opacity 120ms ease',
      }}
    >
      {connections.map((connection, index) => {
        const { from, to } = connection;
        if (!from || !to) {
          return null;
        }

        const color = connection.color || 'blue';
        const style = connection.style || defaultStyle;
        const label = connection.label || '';
        const labelWidth = Math.max(24, label.length * 7 + 12);
        const labelX = (from.x + to.x) / 2;
        const labelY = (from.y + to.y) / 2;
        let path = `M ${from.x} ${from.y}`;

        switch (style) {
          case ConnectionStyle.STRAIGHT:
            path += ` L ${to.x} ${to.y}`;
            break;
          case ConnectionStyle.CURVE:
            path += ` C ${from.x + SVG_CURVE_INTENSITY},${from.y}`;
            path += ` ${to.x - SVG_CURVE_INTENSITY},${to.y} ${to.x},${to.y}`;
            break;
          case ConnectionStyle.SUBWAY: {
            const yDifference = Math.abs(from.y - (to.y - 16));
            path += ` L ${to.x - yDifference} ${from.y}`;
            path += ` L ${to.x - 16} ${to.y} L ${to.x} ${to.y}`;
            break;
          }
          case ConnectionStyle.SUBWAY_SHARP: {
            const offset =
              connection.index === undefined
                ? 16
                : 8 * (connection.index % 32) + 32;
            const cornerX = Math.max(from.x + offset, to.x - offset);
            path += ` L ${cornerX} ${from.y} L ${cornerX} ${to.y} L ${to.x} ${to.y}`;
            break;
          }
        }

        return (
          <g key={index}>
            {onConnectionClick && (
              <path
                d={path}
                fill="transparent"
                stroke="transparent"
                strokeWidth={Math.max(lineWidth, 16)}
                pointerEvents="stroke"
                cursor="pointer"
                onClick={(event) => {
                  event.stopPropagation();
                  onConnectionClick(connection);
                }}
              >
                <title>Click to remove this string</title>
              </path>
            )}
            <path
              className={classes([
                isColorClass(color) && `color-stroke-${color}`,
              ])}
              stroke={isColorClass(color) ? undefined : color}
              d={path}
              fill="transparent"
              strokeWidth={lineWidth}
              pointerEvents="none"
            />
            {(onConnectionLabelClick || label) && (
              <g
                transform={`translate(${labelX}, ${labelY})`}
                pointerEvents={onConnectionLabelClick ? 'all' : 'none'}
                cursor={onConnectionLabelClick ? 'pointer' : undefined}
                onClick={
                  onConnectionLabelClick
                    ? (event) => {
                        event.stopPropagation();
                        onConnectionLabelClick(connection);
                      }
                    : undefined
                }
              >
                <rect
                  x={-labelWidth / 2}
                  y={-10}
                  width={labelWidth}
                  height={20}
                  rx={5}
                  fill="rgba(35, 25, 18, 0.82)"
                  stroke="rgba(255, 255, 255, 0.35)"
                />
                <text
                  x={0}
                  y={4}
                  fill="white"
                  fontSize="11"
                  textAnchor="middle"
                >
                  {label || '+'}
                </text>
                <title>
                  {label ? 'Edit connection label' : 'Add connection label'}
                </title>
              </g>
            )}
          </g>
        );
      })}
    </svg>
  );
}
