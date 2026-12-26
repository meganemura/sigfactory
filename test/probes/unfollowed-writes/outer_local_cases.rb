# frozen_string_literal: true

# Keep each body on one line. With the statements on separate lines a
# local note already gives the union and masks a missing write guard.
CASES = [
  ["times writes the outer local", 'class Q; def get; value = 1; 1.times { value = "changed" }; value; end; end', "Q.new.get"],
  ["times binds its own local", 'class Q; def get; value = 1; 1.times { |value| value = "changed" }; value; end; end', "Q.new.get"]
].freeze
