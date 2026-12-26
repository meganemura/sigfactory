# frozen_string_literal: true

# Apply one exact edit to a single method in a child process. Loading the
# method alone keeps the original constants and the test environment intact.
require "prism"

module Guards
  def self.apply(owner, name, before, after)
    path, start = owner.method(name).source_location
    root = Prism.parse_file(path).value
    node = root.breadth_first_search do |n|
      n.is_a?(Prism::DefNode) && n.name == name && n.location.start_line == start
    end
    source = node.location.slice
    raise "stale edit: #{name}" unless source.scan(before).size == 1
    replacement = source.sub(before) { after }
    raise "bad edit: #{name}" unless Prism.parse_success?(replacement)

    private_method = owner.singleton_class.private_method_defined?(name)
    Sigfactory.module_eval("module #{owner.name.split("::").last}\n#{replacement}\nend", path, start - 1)
    owner.send(:private_class_method, name) if private_method
  end
end
