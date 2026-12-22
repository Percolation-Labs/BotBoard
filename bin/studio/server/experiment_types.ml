exception Invalid of string

type commit = {
  sha : string;
  date : string;
  subject : string;
  files : string list;
}
