# valid? gives what run_validations! gives, which a class may define itself,
# and a record's class may define valid? again.
# The values are what a run of Active Model and Active Record 8.1 gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/parcel_form.rb" => <<~RUBY
      class ParcelForm
        include ActiveModel::Model

        def k0 = valid?

        private

        def run_validations! = :odd
      end
    RUBY
  }
}.freeze
CASES = [["a run_validations! of the class's own", nil, ":odd", "ParcelForm#k0"]].freeze
