# frozen_string_literal: true

# Makes Active Record classes of its own in the booted application,
# declares attachments on a class and on its subclass, and reads the keys
# of attachment_reflections on each class and on a record. Where the
# application does not load Active Storage's engine, it mixes in what the
# engine's load hook mixes into Active Record first. It hands the contract
# the keys it read.

require_relative "../../../conformance"

module AttachmentNamesConformance
end

Contracts::Conformance.run("attachment_names", plan: :required) do |check|
  require "active_storage"
  require "active_storage/reflection"
  require "active_storage/attached"

  unless ActiveRecord::Base.respond_to?(:attachment_reflections)
    ActiveRecord::Base.include(ActiveStorage::Attached::Model)
    ActiveRecord::Base.include(ActiveStorage::Reflection::ActiveRecordExtensions)
    ActiveRecord::Reflection.singleton_class.prepend(ActiveStorage::Reflection::ReflectionExtension)
  end

  # A service given as a Proc keeps has_one_attached from reading the
  # application's storage configuration, which the classes never use.
  service = -> {}
  AttachmentNamesConformance.const_set(:Parcel, Class.new(ActiveRecord::Base) do
    self.table_name = "attachment_names_parcels"
    has_one_attached :label, service: service
    has_many_attached :photos, service: service
  end)
  AttachmentNamesConformance.const_set(:Crate, Class.new(AttachmentNamesConformance::Parcel) do
    has_one_attached :cover, service: service
  end)

  keys = check.observing do
    parcel = AttachmentNamesConformance::Parcel
    crate = AttachmentNamesConformance::Crate
    all = [parcel, crate].flat_map { _1.attachment_reflections.keys } + parcel.allocate.attachment_reflections.keys
    check.holds("each key is a String") { all.all?(String) }
    check.holds("the reader is the class attribute of the locked Active Storage") do
      file = File.join(Gem.loaded_specs.fetch("activestorage").full_gem_path, "lib/active_storage/reflection.rb")
      ActiveRecord::Base.instance_method(:attachment_reflections).source_location&.first == file &&
        ActiveRecord::Base.method(:attachment_reflections).source_location&.first == file
    end
    { "parcel" => parcel.attachment_reflections.keys.join(","), "crate" => crate.attachment_reflections.keys.join(","),
      "parent" => parcel.attachment_reflections.keys.join(","), "record" => parcel.allocate.attachment_reflections.keys.join(",") }
  end
  check.saw(keys:)
end
