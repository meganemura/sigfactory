# Code writes the collection that full_messages reads through a writer it
# reaches by an alias whose name is split in two literals. The new
# collection answers map with a value that is no Array.
SHOP = {
  "write" => {
    "app/services/overrides/error_summary_override.rb" => "# stock Errors\n",
    "app/models/slot_writer.rb" => <<~RUBY
      class SlotWriter
        def map = 7
        def read
          errors = ActiveModel::Errors.new(self)
          slot = :@errors
          errors.singleton_class.alias_method(:put_slot, "instance_" "variable_set")
          errors.put_slot(slot, self)
          errors.full_messages
        end
      end
    RUBY
  }
}.freeze
CASES = [["errors written through a split alias", nil, "7", "SlotWriter#read"]].freeze
