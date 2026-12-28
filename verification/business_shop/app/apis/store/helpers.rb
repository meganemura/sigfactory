# frozen_string_literal: true

module Store
  module Helpers
    def fail_with!(status)
      error!({ message: "failed" }, status)
    end
  end
end
