/* OCaml uses portable negative constants; defer native numbering to its runtime.
   This small internal-API bridge is checked by real TERM/KILL handler tests. */
#define CAML_INTERNALS
#include <caml/mlvalues.h>
#include <caml/signals.h>

CAMLprim value bb_posix_signal(value signal) {
  return Val_int(caml_convert_signal_number(Int_val(signal)));
}
