package body Castle.Meat_Ages is
   function Pounds (S : Stock) return Natural is (S.N);

   function Oldest (S : Stock; Skip : Natural := 0) return Natural is
     (if Skip < S.N then S.Cut (Skip + 1) else No_Date);

   function Same_Age (S : Stock; Skip : Natural := 0) return Natural is
      Last : Natural := Skip;
   begin
      while Last < S.N and then S.Cut (Last + 1) = S.Cut (Skip + 1) loop
         Last := Last + 1;
      end loop;
      return Last - Skip;
   end Same_Age;

   procedure Add (S : in out Stock; Amount : Natural; Cut : Positive) is
      Last : Natural := S.N;
   begin
      if Amount = 0 then
         return;
      end if;
      if Amount > S.Capacity - S.N then
         raise Constraint_Error with "more fresh meat than the load can hold";
      end if;
      while Last > 0 and then S.Cut (Last) > Cut loop
         S.Cut (Last + Amount) := S.Cut (Last);
         Last := Last - 1;
      end loop;
      S.Cut (Last + 1 .. Last + Amount) := [others => Cut];
      S.N := S.N + Amount;
   end Add;

   procedure Move (From, To : in out Stock; Amount : Natural; Reserved : Natural := 0) is
      Skip : constant Natural := Natural'Min (From.N, Reserved);
      N : constant Natural := Natural'Min (From.N - Skip, Amount);
      Done : Natural := 0;
   begin
      if N > To.Capacity - To.N then
         raise Constraint_Error with "fresh meat overflows its destination";
      end if;
      while Done < N loop
         declare
            Take : constant Positive := Positive'Min (N - Done, Same_Age (From, Skip + Done));
         begin
            Add (To, Take, Oldest (From, Skip + Done));
            Done := Done + Take;
         end;
      end loop;
      if N > 0 then
         From.Cut (Skip + 1 .. From.N - N) := From.Cut (Skip + N + 1 .. From.N);
         From.N := From.N - N;
      end if;
   end Move;

   procedure Clear (S : in out Stock) is
   begin
      S.N := 0;
   end Clear;
end Castle.Meat_Ages;
