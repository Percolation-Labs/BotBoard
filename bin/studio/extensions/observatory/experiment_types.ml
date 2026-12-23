exception Invalid of string

type file_stat = {
  path : string;
  added : int;
  deleted : int;
}

type commit = {
  sha : string;
  timestamp : int;
  date : string;
  subject : string;
  files : string list;
  stats : file_stat list;
}

type package = string * string * string list
