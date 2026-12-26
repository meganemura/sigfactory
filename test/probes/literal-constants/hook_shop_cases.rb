# frozen_string_literal: true

# Ruby calls method_added with the name of each method the class defines, a
# call no text shows.
SHOP = { "write" => { "app/models/hook_probe.rb" => <<~SRC } }.freeze
  class HookProbe
    LIMIT = 90
    def self.limit = LIMIT
    def self.method_added(name)
      public_send(name, :LIMIT, :late)
    end
    method_added(:const_defined?)
    def self.run
      class_eval { def const_set = 42 }
      limit
    end
  end
SRC
CASES = [["a hook that runs a name", nil, ":late", "HookProbe.limit"]].freeze
