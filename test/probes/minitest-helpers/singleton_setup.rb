# frozen_string_literal: true

class ActiveSupport::TestCase
  setup do
    def self.count = "ok"
    def self.missing = "ok"
  end
end
