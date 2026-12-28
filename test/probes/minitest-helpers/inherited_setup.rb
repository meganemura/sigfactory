# frozen_string_literal: true

# Shared setup can be registered in an ordinary test file.
module SharedLabels
  def count = "ok"
  def missing = "ok"
end

class ActiveSupport::TestCase
  setup { extend SharedLabels }
end
