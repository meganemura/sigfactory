# The public config writer can replace the root with an Integer even
# though neither the application nor the Rails.root getter changes.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/path_reader.rb" => <<~RUBY
      class PathReader
        def change
          Rails.application.config = Struct.new(:root).new(7)
        end
        def read = Rails.root
      end
    RUBY
  }
}.freeze
CASES = [["replaced configuration", nil, "7", "PathReader#read"]].freeze
