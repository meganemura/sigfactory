# PR #255 tracks ERB.new assigned to a local variable (`t = ERB.new(...)`)
# and checks only reads of `t`, without checking whether the assignment
# expression itself escapes (as a block/lambda return value or into another
# variable).
# [name, source, run-time expression, target]
CASES = [
  [
    "TR1 lambda local write return value runs ERB",
    <<~RUBY,
      require "erb"
      class TR1
        def x = 1
      end
      -> { t = ERB.new("<% class TR1; def x = 's'; end %>") }.call.result
    RUBY
    "TR1.new.x",
    "TR1#x"
  ],
  [
    "TR2 chained assignment escapes ERB",
    <<~RUBY,
      require "erb"
      class TR2
        def x = 1
      end
      other = (t = ERB.new("<% class TR2; def x = 's'; end %>"))
      other.result
    RUBY
    "TR2.new.x",
    "TR2#x"
  ]
].freeze
