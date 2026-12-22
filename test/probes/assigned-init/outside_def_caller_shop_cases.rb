# A class method is given allocate, which runs no initialize, by a call with no
# receiver in a def on the class that is written outside its body. The call in
# the body spells new.
# Only a booted app takes the callers its code shows as all there are, and one
# such place holds back every class, so each case has a file of its own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crating.rb" => <<~RUBY
      class Crating
        def self.build(name) = Crate.public_send(name)
        def self.first = build(:new)
      end

      def Crating.last = build(["al", "locate"].join)
    RUBY
  }
}.freeze
CASES = [
  ["a crate built by a name a def outside the class gives", nil, "nil", "Crate#size"]
].freeze
