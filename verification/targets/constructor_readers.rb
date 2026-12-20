# frozen_string_literal: true

# Run with rails runner in the disposable CodeTriage test app. No row writes.
raise "expected test environment" unless Rails.env.test?

[[User, "github"], [DocMethod, "path"]].each do |model, name|
  column = model.columns_hash.fetch(name)
  raise "unexpected column #{name}" unless column.type == :string && column.null
  [nil, "", "text", "日本語"].each do |input|
    value = model.instantiate(name => input).public_send(name)
    raise "reader mismatch #{name}" unless value == input
  end
  begin
    model.instantiate("id" => 1).public_send(name)
    raise "missing #{name} returned normally"
  rescue ActiveModel::MissingAttributeError
    # Missing projection does not supply a nil argument.
  end
end
puts "Both nullable string readers agree on four values and a missing projection"
