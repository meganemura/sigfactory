# Rails retains the raw default as the first value of a change.
# For a fresh ParcelState, total has the label "ready" but was 0.
SHOP = {
  "write" => {
    "app/models/parcel_state.rb" => <<~RUBY
      class ParcelState < ApplicationRecord
        self.table_name = "orders"
        enum :total, { ready: 0, sent: 1 }, default: :ready

        def current_label = total
        def initial_value = total_was
        def stored_value = total_in_database
        def pending_change = total_change
        def pending_save = total_change_to_be_saved
        def previous_value = total_previously_was
        def before_save_value = total_before_last_save
        def previous_pair = total_previous_change
        def saved_pair = saved_change_to_total
        def regular = status
      end
    RUBY
  }
}.freeze

CASES = [
  ["current label", nil, '"ready"', "ParcelState#current_label"],
  ["ordinary column", nil, '"pending"', "ParcelState#regular"],
  *%w[initial_value stored_value previous_value before_save_value].map { [_1, nil, "0", "ParcelState##{_1}"] },
  *%w[pending_change pending_save previous_pair saved_pair].map { [_1, nil, '[0, "ready"]', "ParcelState##{_1}"] }
].freeze
