# frozen_string_literal: true

# Returning to a previous signature comment must not hide an edit in
# a linked directory. In either case Ruby ends up calling 1.upcase.
module LinkedInputs
  def self.write(dir, type, method, tag)
    Probe.write(dir, "sig/tag.rbs", "# #{tag}\n")
    Probe.write(dir, "sig/extra/box.rbs", "class Box\n  def read: () -> untyped\n  def price: () -> #{type}\nend\n")
    Probe.write(dir, "app/extra/box.rb", "class Box\n  def read = price.#{method}\nend\n")
  end
end
