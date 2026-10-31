import { Box, Button } from 'tgui-core/components';
import { classes } from 'tgui-core/react';

import { useBackend } from '../../backend';
import type { DataCase } from './types';

type Data = {
  cases: DataCase[];
  current_case: number;
};

type TabProps = {
  color: string;
  selected: boolean;
  onClick: () => void;
  children: React.ReactNode;
};

function BoardTab(props: TabProps) {
  const { color, selected, onClick, children } = props;
  return (
    <Box
      onClick={onClick}
      className={classes([
        'BoardTab',
        selected ? 'BoardTab__Selected' : 'BoardTab__Perspective',
        !selected && `BoardTab__${color}`,
      ])}
    >
      <Box className="BoardTab__Contain">{children}</Box>
    </Box>
  );
}

export function BoardTabs({ previewOnly }: { previewOnly: boolean }) {
  const { act, data } = useBackend<Data>();
  const { cases, current_case } = data;

  return (
    <Box className="BoardTabs">
      {cases.map((boardCase, index) => (
        <BoardTab
          selected={index + 1 === current_case}
          color={boardCase.color}
          key={boardCase.ref}
          onClick={() => act('set_case', { case: index + 1 })}
        >
          <span className="BoardTab__Text">{boardCase.name}</span>
          {current_case - 1 === index && !previewOnly && (
            <>
              <Button
                color="transparent"
                className="BoardTab__Button"
                icon="times"
                iconColor="black"
                tooltip="Delete case"
                onClick={(event) => {
                  event.stopPropagation();
                  act('remove_case', { case_ref: boardCase.ref });
                }}
              />
              <Button
                color="transparent"
                className="BoardTab__Button"
                icon="pen"
                iconColor="black"
                tooltip="Rename case"
                onClick={(event) => {
                  event.stopPropagation();
                  act('rename_case', { case_ref: boardCase.ref });
                }}
              />
            </>
          )}
        </BoardTab>
      ))}
      {!previewOnly && (
        <Button
          color="transparent"
          icon="plus"
          tooltip="Add case"
          onClick={() => act('add_case')}
        />
      )}
    </Box>
  );
}
