(* You can use this playground for your own notes or experiments in OCaml.
   Beware that playgrounds don't tend to save super well, so do save things locally
   using the download button! *)
let explode s =
  let rec go i acc =
    if i < 0 then acc
    else go (i-1) (s.[i] :: acc)
  in go (String.length s - 1) []

module type Parser = sig
  type 'a t
  val run : 'a t -> string -> 'a list (* maybe a better generic interface
                                           would give better error responses. *)
  val ( let* ) : 'a t -> ('a -> 'b t) -> 'b t
  val of_value : 'a -> 'a t
  val alt : 'a t -> 'a t -> 'a t
  val fail : 'a t
  val satisfy : (char -> bool) -> char t
  val eof : unit t (* Succeeds if the input is over. *)
end

(* Basic parser:
Most operations result in leaving `match` frames on the stack.

The parser is capable of backtracking arbitrarily at `alt` points which can
result in retaining large input lists for significantly longer than necessary
in the usual case that backtracking more than one character is not necessary.
In functional programming, we call that a "space leak" -- we **temporarily**
are using crazy amounts of memory unecessarily, but it's not a memory leak
because (assuming we don't run _out_ of memory) that memory will be reclaimed.

If the grammar is ambiguous, the parser produces only one of the correct parses.

In follow-up modules, we'll define parsers that fix those problems. 
(In the case of the last "problem," it hurts parser efficiency to solve and so
we will demonstrate it first and then leave it out of future versions. *)
module BasicParser : Parser = struct
  type 'a t = char list -> (char list * 'a) option 
  let run p s = match p (explode s) with
    | None -> []
    | Some (_,v) -> [v]
  let ( let* ) p k = fun input -> match p input with
    | None -> None
    | Some (r, v) -> k v r
  let of_value x = fun input -> Some (input, x)
  let alt p q = fun input -> match p input with
    | None -> q input (* This is where we backtrack "arbitrarily." *)
    | Some (r,x) -> Some (r,x)
  let fail = fun _input -> None
  let satisfy p = fun input -> match input with
    | c :: cs when p c -> Some (cs, c)
    | _ -> None
  let eof = function
    | [] -> Some ([], ())
    | _ -> None
end

(* This variant of the BasicParser can parse ambiguous grammars, producing all
   correct parse trees instead of only one. There's an example below where you
   can try it out and see that the results change. It still has the other
   problems. *)
module AmbiguousParser : Parser = struct
  type 'a t = char list -> (char list * 'a) list 
  let run p s = List.map snd @@ p (explode s)
  let ( let* ) p k = fun input ->
    List.concat_map (fun (rest, x) -> k x rest) (p input)
  let of_value x = fun input -> [input,x]
  let alt p q = fun input -> p input @ q input
  let fail = fun _input -> []
  let satisfy p = function
    | c :: cs when p c -> [cs, c]
    | _ -> []
  let eof = function
    | [] -> [[], ()]
    | _ -> []
end

(* This one backtracks arbitrarily but does not leave match frames on the stack,
   and finds only one parse. *)
module ContinuationParser : Parser = struct
  (* We use a feature of record types to hide the 'r type variable *)
  type 'a t = { run : 'r. char list
                  -> (char list -> 'a -> 'r) (* Succeeded *)
                  -> (unit -> 'r) (* Failed *)
                  -> 'r }
  let run p s = p.run (explode s)
      (fun _remaining x -> [x])
      (fun () -> [])
      
  let ( let* ) p k = {
    run = fun input succeed fail ->
      p.run input (fun rest x -> (k x).run rest succeed fail) fail
  }
  let of_value x = { run = fun input succeed _fail -> succeed input x }
  let alt p q = { run = fun input sc fc ->
      p.run input sc (fun () -> q.run input sc fc) }
  let fail = { run = fun _input _sc fc -> fc () }
  let satisfy p = { run = fun input sc fc -> match input with
      | c :: cs when p c -> sc cs c
      | _ -> fc () }
  let eof = { run = fun input sc fc -> match input with
      | [] -> sc [] ()
      | _ -> fc () }
end

(* This one is "stingy" with backtracking: it will backtrack ONLY IF none of
   the input was consumed between the decision point and the failing point.
   The parser makes this work by tracking _four_ continuations: two for when
   the parser is succeeding and may or may not have consumed inputs, and two
   more corresponding ones for when the parser is failing. *)
(* I don't write `: Parser` because I want to expose the `try` function that
re-introduces arbitrary backtracking, but only on request. Limiting the module's
type would prevent extra functions from being "exported." *)
module StingyParser = struct
  type 'a t = { run : 'r. char list
                  -> (char list -> 'a -> 'r) (* consuming, succeeding *)
                  -> (unit -> 'r)            (* consuming, failing *)
                  -> (char list -> 'a -> 'r) (* empty, succeeding *)
                  -> (unit -> 'r)            (* empty, failing *)
                  -> 'r }
  let run p s =
    let ok _remaining v = [v] in let bad () = [] in
    p.run (explode s) ok bad ok bad
      
  let ( let* ) p k =
    { run = fun input cok cerr eok eerr ->
      (* We're going to run the parser p. What should its continuations be? *)
      (* cok case: run (k x), with all continuations cxx. `p` consumed,
         so bind p k also consumed! *)
          let pcok rest x = (k x).run rest cok cerr cok cerr in
      (* cerr case: use our continuation for consumed-error. *)
      (* eok case: run (k x), and we consume have consumed iff it consumes. *)
          let peok rest x = (k x).run rest cok cerr eok eerr in
      (* eerr case: use our continuation for empty-error. *)
          p.run input pcok cerr peok eerr }
  (* of_value does no parsing, hence consumes no input, and always succeeds. *)
  let of_value x = { run = fun input _cok _cerr eok _eerr -> eok input x }
  (* fail simply fails, without consuming input. *)
  let fail = { run = fun _input _cok _cerr _eok eerr -> eerr () }
  (* `alt` does alternation with backtracking, but only if the first parser
     fails before consuming any input. *)
  let alt p q = { run = fun input cok cerr eok eerr ->
      p.run input cok cerr eok
        (fun () -> q.run input cok cerr eok eerr) }
  let satisfy p = { run = fun input cok _cerr _eok eerr -> match input with
      | c :: cs when p c -> cok cs c
      | _ -> eerr () }
  let eof = { run = fun input _cok _cerr eok eerr -> match input with
      | [] -> eok [] ()
      | _ ->  eerr () } 
  (* Allow `p` to backtrack arbitrarily if it fails. *)
  (* Can't call the function `try` since that's an OCaml keyword. *)
  let try_ (p : 'a t) : 'a t = { run = fun input cok _cerr eok eerr ->
      p.run input cok eerr eok eerr }
end


(* This module of combinators is completely independent of how we define
   parsers. This is abstraction at work! All we need to know is that the parsers
can be sequenced and alternated, and we can get everything else from there. *)
module Combinators (P : Parser) = struct
  include P
  
  let bind = ( let* )
  let map (f : 'a -> 'b) (p : 'a P.t) : 'b P.t =
    let* x = p in
    of_value (f x)
  let ( <$> ) = map
  let ap (pf : ('a -> 'b) P.t) (px : 'a P.t) : 'b P.t =
    let* f = pf in
    f <$> px (* read as "apply f under the parser px" *)
      (* Alternate definition of ap:
     let* f = pf in
     let* x = px in
     of_value (f x) *)
  let ( <*> ) = ap
(* Why define funky operators for these things? Well, the way you might write:
     let mk_thing x y z = Thing (x, y, z)
     mk_thing val1 val2 val3
Using these operators you can now write
     mk_thing <$> parser1 <*> parser2 <*> parser3
And this gives you a parser that runs the parsers1,2,3 in order and combines
their results with `mk_thing`. Trace the types to verify! *)
  let ( <+> ) = alt
  let ( <* ) p q = let* r = p in let* _ = q in of_value r
  let ( *> ) p q = let* _ = p in q
    
    (* Replace the value of a parser with a fixed value. *)
  let const_map x = map (Fun.const x)
  let ( $> ) p x = const_map x p
    
  let string s =
    let rec go cs = match cs with
      | [] -> of_value ()
      | c :: cs -> let* _ = satisfy (( = ) c) in go cs
    in go (explode s)
        
  (* Look at the type of this -- then it should be clear what it does. *)
  let between left right p = left *> p <* right          
  
     (* As seen in class, but defined a bit differently.
     Parse p zero or more times. *)
  let rec many p =
    some p (* Try to parse p "one or more" times... *)
    <+> of_value [] (* If that fails, parse p zero times, producing []. *)
  and some p =
    let* x = p in
    let* rest = many p in
    of_value (x :: rest)
                 
    (* Parse p zero or one times, packing in option. *)
  let optional p = (Option.some <$> p) <+> of_value None
                     
(* Suppose we want to parse a grammar like this:
  Term t ::= t1 "+" t2
     
  If we write (ignoring the issues with let rec)
  let rec term =
    let* t1 = term in
    let* () = literal "+" in
    let* t2 = term in
    of_value ...
  Then when we try to run the `term` parser, the first thing it will try to do
    is to... run the `term` parser! It's an infinite loop!.
    Instead, we want to make sure we're parsing some kind of simpler expression
    that can't contain "+" _followed by zero or more_ copies of "+" and a term.
    That is the purpose of chainl1, or "chain at least one left associatively."
  *)
  (* Some additional flexibility is useful. For instance, we might want to
     parse "+" OR "-" instead of just one, and combine the terms differently
     depending on what operator we saw. So the function takes an `op` parser
     that returns the function that should be used to combine the surrounding
     terms. *)
  let chainl1 (op : ('a -> 'a -> 'a) P.t) (term : 'a P.t) : 'a P.t =
    (* Helper to parse everything after the first term, given its value. *)
    let rec rest x =
      let more =
        let* combine = op in
        let* y = term in
        rest (combine x y)
      in more <+> of_value x
    in 
    bind term rest (* Slightly more efficient than using let* *)

  (* Parse p, and skip all whitespace after. *)
  let lexeme p = p <* many (satisfy (fun c -> List.mem c [' ';'\n';'\t']))
  let digit =
    let* dc = satisfy (fun c -> c >= '0' && c <= '9') in
    of_value (Char.code dc - Char.code '0')
  let digits = (List.fold_left (fun n d -> 10*n + d) 0 <$> some digit)
  let natural = lexeme digits
  let integer =
    let pre = (string "-" $> (fun x -> -x))
              <+> of_value (fun x -> x)
    in pre <*> natural
  let literal s = lexeme (string s)
end

(* Try changing BasicParser to another Parser module below!
The next line of code controls which parser implementation is used in the rest
of the file. *)
module ParserLib = Combinators(BasicParser)
open ParserLib

(* Here's a classic example of an ambiguous grammar, try parsing it
   after changing the module passed to Combinators above.
   Watch several different things happen!
BasicParser finds a correct parse always, after potentially expensive
backtracking when it fails to see `else`.
AmbiguousParser finds all of the correct parses.
ContinuationParser behaves like BasicParser.
StingyParser is less willing to backtrack, and fails to parse the first
example *at all* because the way the code is written, backtracking would be
required to parse that example. *)
(* Exercise: rewrite the `syntax` parser so that StingyParser succeeds
   on both examples. First do this using StingyParser.try. Then do it without
   using try. Doing it without using try improves the performance for ALL
   parser modules! *)

type syntax =
  | IntLit of int
  | BoolLit of bool
  | Plus of syntax * syntax
  | IfThen of syntax * syntax
  | IfThenElse of syntax * syntax * syntax
                  
let rec syntax () : syntax ParserLib.t =
  let ifte =
    let* () = literal "if"   in let* e1 = syntax () in
    let* () = literal "then" in let* e2 = syntax () in
    let* () = literal "else" in let* e3 = syntax () in
    of_value (IfThenElse (e1, e2, e3)) in
  let ift =
    let* () = literal "if"   in let* e1 = syntax () in
    let* () = literal "then" in let* e2 = syntax () in
    of_value (IfThen (e1, e2)) in
  let mk_plus x y = Plus (x, y) in
  let term = ((fun n -> IntLit n) <$> integer) <+>
             (literal "true"  $> BoolLit true) <+>
             (literal "false" $> BoolLit false) <+>
             (* I'd like to write
                between (literal "(") (literal ")") (syntax ()) but this
                cannot work: the call to `syntax ()` has to be evaluated
                immediately... and we are trying to evaluate `syntax ()`!
                Another instance of: lazy programming would make this work. *)
             (let* _ = literal "(" in syntax () <* literal ")") in
  let plus = chainl1 (literal "+" $> mk_plus) term in
  plus <+> ifte <+> ift

let parser = syntax () <* eof (* run this parser *)
let example1 = "if true then if false then 0 else 1"
    (* Example 1 is interesting:
BasicParser and ContinuationParser both attach the `else` to the second `if`.
AmbiguousParser produces two results; depending on which `if` is used.
StingyParser produces NO results: it can't parse this string with this
  grammar! By the time it finds that one of the `if`s does not have an
  `else`, it has consumed much input since it saw either one, and is too
  stingy to backtrack anymore. See if you can fix that by changing the
  design of the parser so that `if ... then ...` is always parsed, and an
  optional `else ...` afterwards determines if we use IfThen or IfThenElse.
  HINT: The word "optional" is not a coincidence in that description. *)
let example2 = "if true then 0 else 1 + 2" (* StingyParser CAN parse this. *)
(* Note that the parser's grammar is such that example2 is unambiguous:
   (if true then 0 else 1) + 2 is not a correct parse.
   AmbiguousParser will not produce it. *)
let example3 = "(if true then 0 else 1) + 2"
                                           
(* The reason that the ocaml code needs the extra let*s and needs `syntax ()`
is because it's not lazy: without all of that, syntax is either value-recursive
(not allowed) or evaluating `syntax ()` requires evaluating `syntax ()`.
In a lazy language, both of these are not issues; a value defined in terms of
itself simply has a pointer to itself at runtime; as long as knowing its value
is not required to _compute_ its value, everything just works. (Otherwise you
get an infinite loop.) In this case, we don't need to know the final parser S
computed by `syntax` in order to construct a parser that refers to it, as long
as we have a pointer to where the parser S will be. But OCaml doesn't know this,
and hence, the value-recursion approach is banned.

Aside: Haskell's standard library includes a module called `Text.Parsec`,
which defines a parser type called `Parser`, which is implemented under the
hood in a manner essentially identical to StingyParser.
*)






