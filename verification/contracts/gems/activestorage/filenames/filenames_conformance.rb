# frozen_string_literal: true

# Asks names of its own for their texts: a plain one, an empty one, one in
# another encoding, and one that holds nil; and runs the def of a blob's
# filename on an object that holds a name. It hands the contract how each
# call ended. It boots no application and stores no file.

require_relative "../../../conformance"

Contracts::Conformance.run("filenames", application: false, plan: :required) do |check|
  # Active Storage 8.0 names OpenSSL and leaves its require to the application.
  require "openssl"
  require "active_storage"

  app = File.join(Gem.loaded_specs.fetch("activestorage").full_gem_path, "app/models/active_storage")
  require File.join(app, "filename") unless ActiveStorage.const_defined?(:Filename)
  # The blob's class needs the engine, so the def runs by its own text.
  source = File.read(File.join(app, "blob.rb"))[/^  def filename\n.*?^  end\n/m]
  holder = Struct.new(:filename)
  blob = Class.new(holder) { class_eval(source) }

  ended = lambda do |&call|
    case check.observing { call.() }
    when ActiveStorage::Filename then "name"
    when String then "text"
    else "other"
    end
  rescue NoMethodError
    "raised"
  end
  name = ActiveStorage::Filename.new("order:1.tar.gz")
  # Version 7.2 takes the base from the name as it was given.
  check.holds("the texts are the parts of the name") { [name.to_s, name.base.tr(":", "-"), name.extension_with_delimiter] == ["order-1.tar.gz", "order-1.tar", ".gz"] }
  check.saw(classes: {
    "filename" => ended.() { blob.new("order.pdf").filename }, "to_s" => ended.() { name.to_s }, "sanitized" => ended.() { name.sanitized }, "base" => ended.() { name.base },
    "extension_with_delimiter" => ended.() { name.extension_with_delimiter },
    "to_s_of_an_empty_name" => ended.() { ActiveStorage::Filename.new("").to_s },
    "to_s_of_a_name_in_another_encoding" => ended.() { ActiveStorage::Filename.new("caf\u00E9.txt".encode("ISO-8859-1")).to_s },
    "to_s_of_no_name" => ended.() { ActiveStorage::Filename.new(nil).to_s }
  })
end
