--  A cook and a carrier serving the cook use the same order. Each
--  attempt must reserve food at a place that this person can reach.
separate (Castle.Colony)
function Fetch_Ingredient (I : Positive) return Boolean is
   Room : constant Natural := Pot_Room;
   --  A successful Go_Take is the end of this decision. Failed
   --  routes leave the stock and its reservations unchanged.
   Usable : constant Per_Kind := Food_Stores.Ingredients;
   Green : Item_Kind := Nothing;

   function Take (K : Item_Kind) return Boolean is
      Want : Natural := Room;
      Available : constant Natural := Usable (K);
   begin
      if Available = 0 then
         return False;
      elsif K = Honey then
         return Go_Take (I, K, 1, For_Pot);
      elsif K in Meat | Fish and then Green /= Nothing then
         Want := Natural'Min (Want, Integer'Max (0, Pot_Goal / 2 - Integer (Pot_Meat)));
      end if;
      declare
         Load : constant Positive := Positive'Min (Carry_Limit (K), Available);
      begin
         return Go_Take (I, K, Positive'Min (Load, Positive'Max (1, Items_For (Want, Stew_Food (K)))), For_Pot);
      end;
   end Take;

   function Vegetables_Or_Grain return Boolean is
     ((Green /= Grain and then Pot_Raw = Pot_Meat and then Food_Stores.Farm_Portion (Usable) > 0
       and then not Camp_Delivery (For_Pot) and then Take (Grain))
      or else (Green /= Nothing and then Take (Green)));

   --  Take_From already prefers the oldest unclaimed fresh cut. Leave
   --  a reserved joint or one in a closed yard to its rightful carrier.
   function Fresh_First return Boolean is
      C : constant Natural := Take_From (I, Meat, For_Pot);
   begin
      return C > 0 and then Cuts.Oldest (Cells (C).Fresh, Cells (C).Outgoing) /= Cuts.No_Date;
   end Fresh_First;
begin
   if Room > 0 then
      for K of Greens_Order loop
         if Usable (K) > 0 then
            Green := K;
            exit;
         end if;
      end loop;

      if 2 * Pot_Meat < Pot_Goal or else Green = Nothing then
         if Usable (Fish) > 0 then
            --  Greens and one pair make a mixed pot. Fill the rest with
            --  larger loads before spending the whole day walking
            --  for another pair. A lone source can still fill a pot.
            if Pot_Meat > 0 then
               return (Pot_Raw = Pot_Meat and then Vegetables_Or_Grain)
                 or else Take (Meat)
                 or else (Pot_Raw /= Pot_Meat and then Vegetables_Or_Grain)
                 or else Take (Fish);
            elsif Usable (Meat) > 0 and then Fresh_First then
               return Take (Meat) or else Take (Fish) or else Vegetables_Or_Grain;
            else
               return Take (Fish) or else Take (Meat) or else Vegetables_Or_Grain;
            end if;
         elsif Usable (Meat) > 0 then
            return Take (Meat);
         end if;
      end if;
      if Green /= Nothing then
         return Vegetables_Or_Grain;
      end if;
   end if;
   --  Never postpone a hungry household's meal for a sweetener.
   return Can_Sweeten and then Usable (Honey) > Reserves (Honey) + Demand (Honey)
     and then not Camp_Delivery (For_Pot)
     and then (for all J in 1 .. N_Members => Band (J).Is_Dead or else not Getting_Hungry (Band (J)))
     and then Take (Honey);
end Fetch_Ingredient;
