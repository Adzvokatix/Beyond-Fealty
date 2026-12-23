with Ada.Numerics;
with Ada.Numerics.Elementary_Functions;
with Castle.Climate;

package body Castle.Deer_Ranges is

   use Castle.Hash;
   use type Castle.Hash.U64;
   use Habitat;

   Land : Range_Map;
   Seed : U64 := 0;
   Built : Boolean := False;
   Families : Natural := 0;

   procedure Prepare (W : Castle.Maps.World) is
   begin
      if Built and then Seed = W.Seed then
         return;
      end if;
      Built := False;
      Survey (W, Land);
      Families := 0;
      for S of Land loop
         if S.Present then
            Families := Families + 1;
         end if;
      end loop;
      Seed := W.Seed;
      Built := True;
   end Prepare;

   function Ready return Boolean is (Built);
   function World_Seed return U64 is (Seed);
   function Count return Natural is (Families);
   function Occupied (Id : Site_Id) return Boolean is (Land (Id).Present);
   function Centre (Id : Site_Id) return Vec3 is (Land (Id).Centre);
   function Family (Id : Site_Id) return U64 is (Land (Id).Seed);

   procedure Nearby (X, Y, Radius : Float; Visit : not null access procedure (Id : Site_Id)) is
      First : constant Site_Id := At_Point (X - Radius, Y - Radius);
      Last  : constant Site_Id := At_Point (X + Radius, Y + Radius);
      Width : constant Natural := (Last - 1) mod Sites_Across - (First - 1) mod Sites_Across;
      Start : Positive := First;
   begin
      while Start <= Last loop
         for Id in Start .. Start + Width loop
            if Land (Id).Present and then
              (Land (Id).Centre.X - X) ** 2 + (Land (Id).Centre.Y - Y) ** 2 <= Radius ** 2
            then
               Visit (Id);
            end if;
         end loop;
         Start := Start + Sites_Across;
      end loop;
   end Nearby;

   Year : constant := 24.0 * Castle.Climate.Days_Per_Year;

   function Class_At (Male : Boolean; Born, Hours : Long_Float) return Castle.Deer.Class is
      Age : constant Float := Float (Hours - Born) / Year;
   begin
      return (if Age < 1.0 then Castle.Deer.Fawn
              elsif not Male then Castle.Deer.Doe
              elsif Age < 2.0 then Castle.Deer.Young_Stag else Castle.Deer.Stag);
   end Class_At;

   function At_Hour (Id : Site_Id; I : Member_Id; Hours : Long_Float) return Animal is
      use Ada.Numerics.Elementary_Functions;
      S : Site renames Land (Id);
      Key : constant U64 := Derive (S.Seed, U64 (100 + I));
      --  Move between two nearby bites of grass, pausing at both ends.
      --  Reduce in double precision before evaluating the slow walk.
      Period : constant Long_Float := 28.0 + 20.0 * Long_Float (Unit (Key));
      Cycles : constant Long_Float := Hours * 60.0 / Period + Long_Float (Unit (Derive (Key, 1)));
      Phase : constant Float := Float (2.0 * (Cycles - Long_Float'Floor (Cycles)));
      Returning : constant Boolean := Phase >= 1.0;
      Elapsed : constant Float := (if Returning then Phase - 1.0 else Phase) * Float (Period * 0.5);
      T : constant Float := Float'Min (Elapsed / 4.0, 1.0);
      Walk : constant Float := T * T * (3.0 - 2.0 * T);
      A : constant Vec3 := S.Feet (I);
      D : constant Vec3 := S.Graze (I) - A;
      Facing : constant Float :=
        (if D.X = 0.0 and then D.Y = 0.0 then 2.0 * Ada.Numerics.Pi * Unit (Derive (Key, 2))
         else Arctan (D.Y, D.X) + (if Returning then Ada.Numerics.Pi else 0.0));
      --  Two mature does, an adult, a yearling and a fawn at the
      --  beginning of year one. Their birthdays do not follow the player.
      Age : constant array (Member_Id) of Long_Float := [3.0, 2.0, 4.0, 1.0, 0.0];
   begin
      return (Seed => Key, Feet => A + D * (if Returning then 1.0 - Walk else Walk),
              Facing => Facing,
              Act => (if Elapsed < 4.0 then Castle.Deer.Idle
                      elsif Elapsed < 6.5 then Castle.Deer.Alert else Castle.Deer.Graze),
              Male => (I = 1 and then Unit (S.Seed) < 0.6) or else (I >= 4 and then Unit (Derive (Key, 3)) < 0.5),
              Born => -Age (I) * Year);
   end At_Hour;
end Castle.Deer_Ranges;
