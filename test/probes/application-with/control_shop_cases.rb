# frozen_string_literal: true

# A list of words that holds "with", and an option of the name, replace
# nothing: the type stays.
SHOP = { "write" => { "app/models/holder.rb" => <<~SRC } }.freeze
  class Holder
    STOPWORDS = %w[was with www].freeze
    include ActiveModel::Validations
    validates :held, format: { with: /Shop/ }
    def held = Rails.application
  end
SRC
CASES = [["no call of with", nil, "Instance[%w[Shop::Application]]", "Holder#held"]].freeze
