# A def that changes a list of its own and asks a constant's list. The frozen
# list has a type for its elements, and no code changes it, so the def keeps
# its result. A list that other code changes, or a copy, says nothing.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/words_note.rb" => <<~RUBY
      class WordsNote
        DROPPED = ["", "a"].freeze
        OPEN_WORDS = ["b"]

        def note = "a_b_c"

        def slug
          words = []
          count = 0
          note.split("_").reject { |word| DROPPED.include?(word) }.each do |word|
            if count + word.length <= 1
              words.push word
              count += word.length
            else
              break
            end
          end
          words.join("_")
        end

        def add = OPEN_WORDS.push(7)

        def last_open
          add
          OPEN_WORDS.last
        end

        def last_of_copy
          words = DROPPED.dup
          words << 7 if DROPPED.size > 1
          words.last
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["a list beside the constant", nil, "\"b\"", "WordsNote#slug"],
  ["a list that code changes", nil, "7", "WordsNote#last_open"],
  ["a copy", nil, "7", "WordsNote#last_of_copy"]
].freeze
