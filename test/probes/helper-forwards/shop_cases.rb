# frozen_string_literal: true

# What helper_method writes calls the controller's method of the name, which a
# concern may define. Of two concerns the last included answers, a prepended
# module answers before the class, and a controller below may answer in its own
# way.
# [name, nil, run-time value, target]
CONCERN = ->(name, word, value) { "module #{name}\n  extend ActiveSupport::Concern\n  included { helper_method :#{word} }\n  def #{word} = #{value}\nend\n" }
SHOP = { "write" => {
  "app/controllers/concerns/hf_named.rb" => CONCERN.("HfNamed", "hfname", "\"a\""),
  "app/controllers/hf_one_controller.rb" => "class HfOneController < ActionController::Base\n  include HfNamed\nend\n",
  "app/controllers/concerns/hf_first.rb" => CONCERN.("HfFirst", "hfboth", "\"a\""),
  "app/controllers/concerns/hf_last.rb" => CONCERN.("HfLast", "hfboth", "1"),
  "app/controllers/hf_two_controller.rb" => "class HfTwoController < ActionController::Base\n  include HfFirst\n  include HfLast\nend\n",
  "app/controllers/concerns/hf_over.rb" => CONCERN.("HfOver", "hfover", "\"a\""),
  "app/controllers/concerns/hf_ahead.rb" => "module HfAhead\n  def hfover = 1\nend\n",
  "app/controllers/hf_three_controller.rb" => "class HfThreeController < ActionController::Base\n  include HfOver\n  prepend HfAhead\nend\n",
  "app/controllers/concerns/hf_below.rb" => CONCERN.("HfBelow", "hfbelow", "\"a\""),
  "app/controllers/hf_four_controller.rb" => "class HfFourController < ActionController::Base\n  include HfBelow\nend\n",
  "app/controllers/hf_five_controller.rb" => "class HfFiveController < HfFourController\n  def hfbelow = 1\nend\n"
} }.freeze
CASES = [
  ["HF1 a concern", nil, "\"a\"", "HfOneController::HelperMethods#hfname"],
  ["HF2 the last of two concerns", nil, "1", "HfTwoController::HelperMethods#hfboth"],
  ["HF3 a prepended module", nil, "1", "HfThreeController::HelperMethods#hfover"],
  ["HF4 a controller below", nil, "1", "HfFourController::HelperMethods#hfbelow"]
].freeze
