import type { BooleanLike } from 'tgui-core/react';

import type { Connection } from '../common/Connections';

export type DataCase = {
  ref: string;
  name: string;
  color: string;
  evidences: DataEvidence[];
  connections: Connection[];
  regions: DataRegion[];
  labels: DataSectionLabel[];
};

export type DataEvidence = {
  ref: string;
  name: string;
  description: string;
  type: 'photo' | 'paper' | 'item' | 'note';
  x: number;
  y: number;
  card_color: string;
  ruled_out: BooleanLike;
  paper_collapsed: BooleanLike;
  tag: string;
  group_id?: string;
  photo_url?: string;
  text?: string;
  icon_url?: string;
  connections: string[];
};

export type DataRegion = {
  ref: string;
  name: string;
  color: string;
  x: number;
  y: number;
  width: number;
  height: number;
};

export type DataSectionLabel = {
  ref: string;
  text: string;
  color: string;
  x: number;
  y: number;
};

export type EvidenceFn = (evidence: DataEvidence) => void;
