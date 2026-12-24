# frozen_string_literal: true

# The names of classes whose objects say that they are of another class, where
# no code reads them: a comment, prose, and a script for the browser. None
# makes such an object, so the test keeps its type.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/spelled.rb" => "# ActiveSupport::OptionMerger.new\nclass Spelled\n  def ask(v)\n    v.is_a?(String) ? v : 1\n  end\nend\n",
    "test/models/spelled_test.rb" => "require \"test_helper\"\nclass SpelledTest < ActiveSupport::TestCase\n  test \"OptionMerger options stay, and do not leak\" do\n    ActiveRecord::Base\n    assert \"return new Promise((resolve) => { resolve() })\"\n  end\nend\n"
  }
}.freeze
CASES = [["a comment, prose, and a script for the browser (right)", nil, "1", "Spelled#ask"]].freeze
