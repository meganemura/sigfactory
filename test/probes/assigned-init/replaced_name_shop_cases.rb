# A string that every caller of a class method spells is replaced in place
# before the call by that name, so it is allocate, which runs no initialize.
# Only a booted app takes the callers its code shows as all there are, and one
# such place holds back every class, so each case has a file of its own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crating.rb" => <<~RUBY
      class Crating
        def self.build(on, name, other)
          name.replace(other)
          on.public_send(name)
        end

        def self.crate = build(Crate, "dup", ["al", "locate"].join)
      end
    RUBY
  }
}.freeze
CASES = [
  ["a crate built by a name replaced in place", nil, "nil", "Crate#size"]
].freeze
