package body Castle.Tool_Wear is
   procedure Check_Hook (S : Spares; N : Natural) is
   begin
      if N > S.Hooks then
         raise Constraint_Error with "the rack has no hook" & N'Image;
      end if;
   end Check_Hook;

   function Due (S : Spares; T : Tool; Hook : Positive) return Boolean is
     (S.Wear (T, Hook) >= Service_After (T));

   function Uses (S : Spares; T : Tool; Hook : Positive) return Natural is
   begin
      Check_Hook (S, Hook);
      return S.Wear (T, Hook);
   end Uses;

   function Any_Worn (S : Spares) return Boolean is (for some N of S.Wear => N > 0);

   function All_Due (S : Spares; T : Tool; Hung : Natural; Packed : Natural := 0) return Boolean is
   begin
      Check_Hook (S, Hung);
      return Hung > Packed and then (for all Hook in Packed + 1 .. Hung => Due (S, T, Hook));
   end All_Due;

   procedure Hang (S : in out Spares; T : Tool; Hung, Uses : Natural) is
   begin
      if Hung >= S.Hooks then
         raise Constraint_Error with "no free hook for the " & Name (T);
      end if;
      Restore (S, T, Hung + 1, Uses);
   end Hang;

   procedure Take (S : in out Spares; T : Tool; Hung : Natural; Uses : out Natural;
                   Packed : Natural := 0) is
      Best : Positive := Packed + 1;
   begin
      Check_Hook (S, Hung);
      if Hung <= Packed then
         raise Constraint_Error with "no spare " & Name (T) & " to take";
      end if;
      for Hook in Packed + 2 .. Hung loop
         if S.Wear (T, Hook) < S.Wear (T, Best) then
            Best := Hook;
         end if;
      end loop;
      Uses := S.Wear (T, Best);
      S.Wear (T, Best) := S.Wear (T, Hung);
      S.Wear (T, Hung) := 0;
   end Take;

   function Service (S : in out Spares; T : Tool; Hung : Natural; Packed : Natural := 0) return Boolean is
   begin
      Check_Hook (S, Hung);
      for Hook in Packed + 1 .. Hung loop
         if Due (S, T, Hook) then
            S.Wear (T, Hook) := 0;
            return True;
         end if;
      end loop;
      return False;
   end Service;

   procedure Restore (S : in out Spares; T : Tool; Hook : Positive; Uses : Natural) is
   begin
      Check_Hook (S, Hook);
      if Uses > Service_After (T) then
         raise Constraint_Error with "too much wear for the " & Name (T);
      end if;
      S.Wear (T, Hook) := Uses;
   end Restore;

   procedure Clear (S : in out Spares) is
   begin
      S.Wear := [others => [others => 0]];
   end Clear;
end Castle.Tool_Wear;
