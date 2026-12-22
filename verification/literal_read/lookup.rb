class ParentProbe
  LIMIT = "parent"
end
class ChildProbe < ParentProbe
  def self.limit = LIMIT
  EARLY = limit
  LIMIT = 90
  def self.drop = remove_const(:LIMIT)
end
module Lexical
  class Reader < ChildProbe
    def self.limit = LIMIT
  end
  BEFORE = Reader.limit
  LIMIT = :shadow
end
seen = [ChildProbe::EARLY, ChildProbe.limit, Lexical::BEFORE, Lexical::Reader.limit]
ChildProbe.drop
seen << ChildProbe.limit
raise unless seen == ["parent",90,90,:shadow,"parent"]
p seen
