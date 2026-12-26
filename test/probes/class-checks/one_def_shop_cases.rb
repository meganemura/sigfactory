# frozen_string_literal: true

# A check of a class at the head of a def that another value still passes, for
# a reason in that def or in its class alone. Each method but the first takes a 1 and ends.
SHOP = {
  "write" => {
    "app/models/gate.rb" => <<~RUBY
      class Gate
        def plain(row)
          raise TypeError unless Customer === row

          row.to_s
        end

        def rescued(row)
          raise TypeError unless Customer === row

          row.email
        rescue TypeError
          nil
        end

        def rescued_there(row)
          begin
            raise TypeError unless Customer === row
          rescue TypeError
            nil
          end
          row.to_s
        end

        def written(row)
          row = Customer.first!
          raise TypeError unless Customer === row

          row.email
        end

        def returned(row)
          return if row == 1
          raise TypeError unless Customer === row

          row.email
        end

        def some_ways(row, strict = false)
          raise TypeError if strict && !(Customer === row)

          row.to_s
        end

        def either(row)
          raise TypeError unless Customer === row || row == 1

          row.to_s
        end

        def in_a_block(row)
          [].each { raise TypeError unless Customer === row }
          row.to_s
        end

        def in_a_proc(row)
          check = -> { raise TypeError unless Customer === row }
          [check, row].size
        end

        def ensured(row)
          raise TypeError unless Customer === row

          row.email
        ensure
          return 1
        end

        def by_default(row = 1)
          raise TypeError unless Customer === row || row == 1

          row.to_s
        end

        def thrown(row)
          throw :done unless Customer === row

          row.email
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["CC nothing of the kind, so the class is written", nil, "Instance[%w[Customer Object]]", "Gate#plain(row!)"],
  ["CC the def rescues the check's error", nil, "1", "Gate#rescued(row!)"],
  ["CC a begin around the check rescues it", nil, "1", "Gate#rescued_there(row!)"],
  ["CC the check asks another value of the name", nil, "1", "Gate#written(row!)"],
  ["CC the def ends before the check", nil, "1", "Gate#returned(row!)"],
  ["CC the check stands under a flag", nil, "1", "Gate#some_ways(row!)"],
  ["CC the check lets another value pass", nil, "1", "Gate#either(row!)"],
  ["CC the check stands in a block that may not run", nil, "1", "Gate#in_a_block(row!)"],
  ["CC the check stands in a lambda nobody calls", nil, "1", "Gate#in_a_proc(row!)"],
  ["CC an ensure returns", nil, "1", "Gate#ensured(row!)"],
  ["CC the default is of another class", nil, "1", "Gate#by_default(row!)"],
  ["CC a throw that a caller catches", nil, "1", "Gate#thrown(row!)"]
].freeze
