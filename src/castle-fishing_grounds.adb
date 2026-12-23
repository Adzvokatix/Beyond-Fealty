package body Castle.Fishing_Grounds is
   package Banks renames Castle.Fishing_Banks;
   package Nav renames Castle.Nav;
   use type Banks.Finding;
   use type Banks.Spot;
   use type Castle.Math.Vec3;
   use type Nav.Outcome;

   function Feedback (D : Decision) return String is
     (case D.Result is
         when Granted   => "The bank is accessible both ways",
         when Refused   => Banks.Feedback (D.Reason),
         when Overlap   => "Another fishing ground uses this casting space",
         when Full      => "Withdraw a fishing ground before marking another",
         when No_Return => "No walking route back from the bank",
         when Unmarked  => "This fishing ground is no longer marked");

   function Free_Of (List : Grounds; Last : Natural; Place : Banks.Spot) return Boolean is
     (for all I in 1 .. Last =>
        (for all J in 1 .. List (I).Count =>
           Banks.Apart (List (I).Rods (J), Place, Same_Bank => False)));

   function Valid (List : Grounds) return Boolean is
   begin
      for Id in List'Range loop
         declare
            G : Ground renames List (Id);
         begin
            if not G.Count'Valid then
               return False;
            elsif G.Count = 0 then
               if G /= Ground'(others => <>) then
                  return False;
               end if;
            else
               for Rod in Rod_Id loop
                  if Rod <= G.Count then
                     if not Banks.Possible (G.X, G.Y, G.Rods (Rod))
                       or else not Free_Of (List, Id - 1, G.Rods (Rod))
                     then
                        return False;
                     end if;
                  elsif G.Rods (Rod) /= Banks.Spot'(others => <>) then
                     return False;
                  end if;
               end loop;
               if G.Count = 2 and then not Banks.Apart (G.Rods (1), G.Rods (2)) then
                  return False;
               end if;
            end if;
         end;
      end loop;
      return True;
   end Valid;

   function Walks
     (W : Castle.Maps.World; Origin : Castle.Math.Vec3; Place : Banks.Spot;
      Within : Nav.Region; Budget : Positive) return Decision is
      Way : Nav.Route;
      Reason : Banks.Finding;
      Start : Castle.Math.Vec3;
   begin
      Banks.Approach (W, Origin, Place, Within, Way, Reason, Budget);
      if Reason /= Banks.Ready then
         return (Refused, Reason);
      end if;
      --  The starting row can differ by a step on sloping ground.
      --  Return to that very floor, even with a bridge overhead.
      Start := Way.Pts (1).P;
      Way := Nav.Plan (Place.Feet, Start, Budget => Budget, Within => Within, Refuse => True);
      if Way.Result /= Nav.Found or else Way.N = 0 or else Way.Pts (1).P /= Place.Feet
        or else Way.Pts (Way.N).P /= Start
      then
         return (No_Return, Banks.No_Path);
      end if;
      return (Granted, Banks.Ready);
   end Walks;

   procedure Mark
     (List : in out Grounds; W : Castle.Maps.World; X, Y : Float;
      Origin : Castle.Math.Vec3; Within : Nav.Region;
      Id : out Natural; D : out Decision; Budget : Positive := 12_000) is
      Slot : Natural := 0;
      B : Banks.Bank;
      Proposed : Ground := (X => X, Y => Y, others => <>);
   begin
      Id := 0;
      for I in List'Range loop
         if List (I).Count = 0 then
            Slot := I;
            exit;
         end if;
      end loop;
      if Slot = 0 then
         D := (Full, Banks.Ready);
         return;
      end if;

      B := Banks.Survey (W, X, Y, Within);
      if B.Result /= Banks.Ready then
         D := (Refused, B.Result);
         return;
      end if;
      for I in 1 .. B.Count loop
         if not Free_Of (List, List'Last, B.Rods (I)) then
            D := (Overlap, Banks.Ready);
            return;
         end if;
      end loop;

      D := (Refused, Banks.No_Path);
      for I in 1 .. B.Count loop
         declare
            Test : constant Decision := Walks (W, Origin, B.Rods (I), Within, Budget);
         begin
            if Test.Result = Granted then
               Proposed.Count := Proposed.Count + 1;
               Proposed.Rods (Proposed.Count) := B.Rods (I);
            elsif I = 1 or else Test.Result = No_Return then
               D := Test;
            end if;
         end;
      end loop;
      if Proposed.Count > 0 then
         List (Slot) := Proposed;
         Id := Slot;
         D := (Granted, Banks.Ready);
      end if;
   end Mark;

   procedure Withdraw (List : in out Grounds; Id : Ground_Id) is
   begin
      List (Id) := (others => <>);
   end Withdraw;

   function Check_Access
     (List : Grounds; Id : Ground_Id; Rod : Rod_Id; W : Castle.Maps.World;
      Origin : Castle.Math.Vec3; Within : Nav.Region;
      Budget : Positive := 12_000) return Decision is
   begin
      if Rod > List (Id).Count then
         return (Unmarked, Banks.Ready);
      end if;
      return Walks (W, Origin, List (Id).Rods (Rod), Within, Budget);
   end Check_Access;
end Castle.Fishing_Grounds;
