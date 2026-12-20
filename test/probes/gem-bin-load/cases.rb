# PR #264 treats `load Gem.bin_path("a", "b")` as a non-computed path without
# checking whether `Gem` is shadowed in the lexical nesting or `Gem.bin_path`
# is overridden by the app.
# [name, source, run-time expression, target]
CASES = [
  [
    "GB1 shadowed Gem.bin_path loads arbitrary file",
    <<~RUBY,
      require "tempfile"
      class GB1
        def x = 1
        module Gem
          def self.bin_path(_g, _e)
            f = Tempfile.new(["gb1", ".rb"])
            f.write("class GB1; def x = 's'; end\\n")
            f.close
            f.path
          end
        end
        load Gem.bin_path("a", "b")
      end
    RUBY
    "GB1.new.x",
    "GB1#x"
  ]
].freeze
