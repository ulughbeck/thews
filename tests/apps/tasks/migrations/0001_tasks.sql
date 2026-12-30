-- Applied once, when the first version is deployed. For a change, add another file such as 0002_labels.sql.
-- `if not exists` is for apps made before this template had migrations: they already have the table.
create table if not exists tasks (
  id integer primary key,
  title text not null,
  due text not null,
  done integer not null default 0,
  note text not null default ''
);
create index tasks_due on tasks (done, due);
