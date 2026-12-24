# frozen_string_literal: true

# A mixin written with define_method answers the refusal and returns.
# The values are the ones Rails 8.1 gives.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/channels/gate/connection.rb" => <<~RUBY,
      module Gate
        class Connection < ActionCable::Connection::Base
          def guest = known(false)

          private

          def known(found)
            if found
              "a guest"
            else
              reject_unauthorized_connection
            end
          end

          def named(found) = (String.new("a guest") if found) || reject_unauthorized_connection
        end
      end
    RUBY
    "app/channels/gate/quiet_connection.rb" => <<~RUBY
      module Gate
        class QuietConnection < Connection
          private

          define_method(:reject_unauthorized_connection) { :refused }
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["an exit that returns", nil, ":refused", "Gate::Connection#known"],
  ["an exit after or that returns", nil, ":refused", "Gate::Connection#named"]
].freeze
