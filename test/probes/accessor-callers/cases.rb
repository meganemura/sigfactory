# A plain stand-in exercises the refusal boundary without Rails. The
# booted positive control and mass assignment checks live in the test.
BASE = <<~RUBY
  class ApplicationRecord
    def assign_attributes(attrs)
      attrs.each { |key, value| public_send(key.to_s + "=", value) }
    end
    alias attributes= assign_attributes
  end
  class Parcel < ApplicationRecord
    attr_accessor :editor
  end
  class Clerk < ApplicationRecord
    def label
      item = Parcel.new
      item.editor = "west"
      item.editor
    end
  end
RUBY
CASES = [
  'item.send(:editor=, 1)',
  'item.public_send(["edit", "or="].join, 1)',
  'item.method(:editor=).call(1)',
  'item.assign_attributes(editor: 1)',
  'item.attributes = {editor: 1}',
  'item.instance_variable_set(:@editor, 1)',
  'item.editor, other = 1, 2',
  'item.editor ||= 1'
].map.with_index do |write, i|
  source = BASE + "class Other\n  def change(item)\n    #{write}\n  end\nend\n"
  ["Accessor caller #{i} #{write}", source, "p = Parcel.new; Other.new.change(p); p.editor", "Parcel#editor"]
end.freeze
