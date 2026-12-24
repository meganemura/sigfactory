# A list under a constant that code reaches by a name it computes. No frozen
# list can change so, and the frozen one keeps its elements.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/sizes_note.rb" => <<~RUBY,
      class SizesNote
        ALL_SIZES = %w[a b]
        FIXED_SIZES = %w[a b].freeze

        def go(kind = "ALL")
          self.class.const_get([kind, "SIZES"].join("_")) << :odd
        end

        def last_size
          ALL_SIZES.last
        end

        def fixed_size
          FIXED_SIZES.last
        end
      end
    RUBY
    "app/models/colors_note.rb" => <<~RUBY
      class ColorsNote
        ALL_COLORS = %w[a b]

        def go(names = ColorsNote.constants)
          names.map { |name| "ColorsNote::\#{name}".constantize }.first.push(:odd)
        end

        def last_color
          ALL_COLORS.last
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["joined name", nil, ":odd", "SizesNote#last_size"],
  ["frozen", nil, "\"b\"", "SizesNote#fixed_size"],
  ["constantize", nil, ":odd", "ColorsNote#last_color"]
].freeze
