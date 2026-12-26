# frozen_string_literal: true

# Both defs give a String or raise, as Rails's own method always does.
# The values are the ones Rails 8.1 gives.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/channels/gate/connection.rb" => <<~RUBY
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
  }
}.freeze
CASES = [
  ["an exit that raises", nil, "\"a guest\"", "Gate::Connection#known"],
  ["an exit after or that raises", nil, "\"a guest\"", "Gate::Connection#named"]
].freeze
