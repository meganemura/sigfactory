# Ruby itself calls method_added with the name of each method a class defines,
# so the hook is given allocate, which runs no initialize. Every call that the
# checked files write spells new.
# Only a booted app takes the callers its code shows as all there are, and one
# such place holds back every class, so each case has a file of its own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crating.rb" => <<~RUBY
      class Crating
        def self.method_added(name)
          @crate = Crate.public_send(name)
        end
        method_added(:new)

        def allocate = nil
      end
    RUBY
  }
}.freeze
CASES = [
  ["a crate built by a name Ruby gives a hook", nil, "nil", "Crate#size"]
].freeze
