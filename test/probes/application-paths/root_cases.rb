# Replacing a method on the existing configuration bypasses config=.
# Array#join succeeds but returns a String instead of a Pathname.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/library_probe.rb" => <<~RUBY
      class LibraryProbe
        def switch = Rails.application.config.define_singleton_method(:root) { ["tmp", "file"] }
        def location = Rails.root
        def joined = Rails.root.join("/")
      end
    RUBY
  }
}.freeze
CASES = [
  ["singleton root", nil, '["tmp", "file"]', "LibraryProbe#location"],
  ["joined root", nil, '"tmp/file"', "LibraryProbe#joined"]
].freeze
