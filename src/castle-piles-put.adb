with Castle.Figures;
with Castle.Math; use Castle.Math;
with Castle.Poses;
with Castle.Props;

procedure Castle.Piles.Put (On_Bed : Bed; Kind : Goods; Amount : Natural; Bundle : Positive := 1;
                            Board : Positive := 1) is
   Count : constant Natural := (if Kind = Logs then Amount / Bundle else (Amount + Bundle - 1) / Bundle);
   Parts : Castle.Figures.Placements (1 .. Count);
begin
   if Amount = 0 then
      return;
   end if;
   for N in Parts'Range loop
      Parts (N) := Place (On_Bed, Kind, N, (if N < Count then 1.0
                                          else Float ((Amount - 1) mod Bundle + 1) / Float (Bundle)));
   end loop;
   if Kind = Logs and then Amount mod Bundle > 0 then
      --  Leave the split boards in the next log's place. Each bout
      --  removes one, with the cut face of the last board uppermost.
      declare
         Slot : constant Castle.Poses.Frame := Place (On_Bed, Logs, Count + 1);
         Left : constant Natural := Amount mod Bundle;
         Boards : Castle.Figures.Placements (1 .. (Left + Board - 1) / Board);
         Rise : constant Float := 0.20 * Float (Board) / Float (Bundle);
      begin
         for K in Boards'Range loop
            Boards (K) :=
              (Slot.X, Slot.Y * 0.76, Slot.Z * (Rise * 3.8),
               Slot.O - Slot.X * 0.5 + Slot.Z * (Rise * (Float (K) - 0.5)));
         end loop;
         Castle.Figures.Add_Rigid (Castle.Props.Rail (Plank => True), Boards);
      end;
   end if;
   Castle.Figures.Add_Rigid
     ((case Kind is when Logs => Castle.Props.Log, when Sheaves => Castle.Props.Sheaf,
                    when Stones => Castle.Props.Stone), Parts);
end Castle.Piles.Put;
