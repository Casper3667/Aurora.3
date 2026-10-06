import { classes } from 'tgui-core/react';

import { CSS_COLORS } from '../../constants';

const SVG_CURVE_INTENSITY = 64;

export enum ConnectionStyle {
  CURVE = 'curve',
  SUBWAY = 'subway',
  SUBWAY_SHARP = 'subway sharp',
}

export type Coordinates = {
  x: number;
  y: number;
};

export type Connection = {
  from: Coordinates;
  to: Coordinates;
  color?: string;
  style?: ConnectionStyle;
  ref?: string;
  index?: number;
};

type Props = {
  connections: Connection[];
  zLayer?: number;
  lineWidth?: number;
};

export function Connections(props: Props) {
  const { connections, zLayer = -1, lineWidth = 2 } = props;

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
      }}
    >
      {connections.map((connection, index) => {
        const { from, to } = connection;
        if (!from || !to) {
          return null;
        }

        const color = connection.color || 'blue';
        const style = connection.style || ConnectionStyle.CURVE;
        let path = `M ${from.x} ${from.y}`;

        switch (style) {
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
          <path
            className={classes([
              isColorClass(color) && `color-stroke-${color}`,
            ])}
            stroke={isColorClass(color) ? undefined : color}
            key={index}
            d={path}
            fill="transparent"
            strokeWidth={lineWidth}
          />
        );
      })}
    </svg>
  );
}
