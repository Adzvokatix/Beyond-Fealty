separate (Castle.Colony)
package body Food_Stores is
   --  One view per decision. Any successful pickup can change Outgoing
   --  before the next worker thinks, even during the same colony tick.
   type Allocation is record
      Available : Per_Kind := [others => 0];
      Winter    : Per_Kind := [others => 0];
      Daily     : Float := 0.0;
   end record;

   function Hold_Active return Boolean is (Store_Days > 0 and then not Winter_Hold_Lifted);

   function Share (Desperate : Boolean := False) return Allocation is
      A : Allocation;
      At_Camp : Natural := 0;
   begin
      for C in 1 .. N_Cells loop
         declare
            Place : Cell renames Cells (C);
            K : constant Item_Kind := Place.Kind;
         begin
            if Place.Count > Place.Outgoing then
               declare
                  Free : constant Natural := Place.Count - Place.Outgoing;
               begin
                  A.Available (K) := A.Available (K) + Free;
                  if K = Meat and then Place.Zone = Camp_Zone_N then
                     At_Camp := At_Camp + Free;
                  end if;
               end;
            end if;
         end;
      end loop;
      if Desperate or else not Hold_Active then
         return A;
      end if;

      A.Daily := Day_Need;
      declare
         Day_Points : constant Natural := Natural (Free_Day * A.Daily);
         Total : Natural := Pot_Stew + Pot_Raw;
         Left : Integer := Integer (Float (Store_Days) * A.Daily);
         For_Next_Pot : Natural := 0;
      begin
         --  Only the surplus can go into the winter store. The order
         --  excludes fresh fish and counts the day's pot once.
         for K of Keep_Order loop
            Total := Total + A.Available (K) * Stew_Food (K);
         end loop;
         Left := Integer'Min (Left, Integer'Max (0, Total - Day_Points));
         --  Before the storehouse opens, protect only the square's
         --  unclaimed meat for the next pot. Later foods fill the gap.
         if Corner_Meals_On and then Camp_Built and then Corner_Places > 0 and then not Store_Stands then
            For_Next_Pot := Natural'Min
              (At_Camp, Natural'Min (Cook_Keeps / 2, Integer'Max (0, Day_Points - Pot_Stew - Pot_Raw))
                 / Stew_Food (Meat));
         end if;
         for K of Keep_Order loop
            exit when Left <= 0;
            declare
               Have : constant Natural := A.Available (K) - (if K = Meat then For_Next_Pot else 0);
               Per : constant Positive := Stew_Food (K);
               Take : constant Natural := Natural'Min (Have, (Left + Per - 1) / Per);
            begin
               A.Winter (K) := Take;
               A.Available (K) := A.Available (K) - Take;
               Left := Left - Take * Per;
            end;
         end loop;
      end;
      return A;
   end Share;

   function Held (K : Item_Kind) return Natural is
     (if Hold_Active and then Stew_Food (K) > 0 and then K /= Fish then Share.Winter (K) else 0);

   function Held_Days return Float is
      Points : Natural := 0;
   begin
      if not Hold_Active then
         return 0.0;
      end if;
      declare
         A : constant Allocation := Share;
      begin
         for K of Keep_Order loop
            Points := Points + A.Winter (K) * Stew_Food (K);
         end loop;
         return (if A.Daily > 0.0 then Float (Points) / A.Daily else 0.0);
      end;
   end Held_Days;

   function Ingredients return Per_Kind is (Share.Available);

   function Stew_Stock return Natural is
      Stock : constant Per_Kind := Ingredients;
      N : Natural := Stock (Fish) * Stew_Food (Fish);
   begin
      for K of Keep_Order loop
         N := N + Stock (K) * Stew_Food (K);
      end loop;
      return N;
   end Stew_Stock;

   --  A working farm lets the cook take one basket of food grain.
   --  Sowing seed has its own stock.
   function Farm_Portion (Stock : Per_Kind) return Natural is
     (if Farm_Pots_On and then Field_Work_On
        and then (for some Z in 1 .. N_Zones => Seeds.Farm (Z) and then Zones (Z).Built)
      then Natural'Min (Stock (Grain), Carry_Limit (Grain)) else 0);

   function For_Cook (Stock : Per_Kind) return Per_Kind is
      Kept : Per_Kind := [others => 0];
      Left : Integer := Cook_Keeps;
   begin
      if not Hold_On or else not Camp_Built or else not Has_Cook then
         return Kept;
      end if;
      Left := Left - Natural'Min (Cook_Keeps / 2, Stock (Meat) * Stew_Food (Meat)
                                  + Stock (Fish) * Stew_Food (Fish));
      Left := Left - Farm_Portion (Stock) * Stew_Food (Grain);
      for K of Greens_Order loop
         exit when Left <= 0;
         declare
            Per : constant Positive := Stew_Food (K);
            Take : constant Natural := Natural'Min (Stock (K), (Left + Per - 1) / Per);
         begin
            if Raw_Food (K) > 0 then
               Kept (K) := Take;
            end if;
            Left := Left - Take * Per;
         end;
      end loop;
      return Kept;
   end For_Cook;

   function Cook_Held (K : Item_Kind) return Natural is
     (if Raw_Food (K) = 0 or else not Hold_On then 0 else For_Cook (Ingredients) (K));

   function Ready_To_Eat (Desperate : Boolean := False) return Per_Kind is
      Stock : constant Per_Kind := Share (Desperate).Available;
      Kept : constant Per_Kind := (if Desperate then [others => 0] else For_Cook (Stock));
      Ready : Per_Kind := [others => 0];
   begin
      for K of Raw_Order loop
         Ready (K) := Stock (K) - Kept (K);
      end loop;
      return Ready;
   end Ready_To_Eat;
end Food_Stores;
