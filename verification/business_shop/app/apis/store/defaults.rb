# frozen_string_literal: true

module Store
  module Defaults
    extend ActiveSupport::Concern

    included do
      format :json
      helpers Store::Helpers
      rescue_from ActiveRecord::RecordNotFound do
        error!({ message: "missing" }, 404)
      end
    end
  end
end
