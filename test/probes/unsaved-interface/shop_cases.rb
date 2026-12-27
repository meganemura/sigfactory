# A method that returns Model.new is typed Model & Model::_Unsaved.
# The unsaved interface lists methods that RBS::Test asks the record to
# answer in public, with a parameter list the Ruby method can take.
# Coupon.new is unsaved (id nil), and it does not answer that list:
# dup and tap take no rest argument, and initialize_copy is private.
# The values are what Active Record 8.1 gives at run time.
# [name, nil, run-time value, target]
COUPON = %w[
  Coupon Labelled Coupon::GeneratedAssociationMethods Coupon::GeneratedAttributeMethods
  ApplicationRecord ApplicationRecord::GeneratedAssociationMethods ApplicationRecord::GeneratedAttributeMethods
  ActiveRecord::Base GlobalID::Identification ActiveRecord::Marshalling::Methods ActiveRecord::Suppressor
  ActiveRecord::SignedId ActiveRecord::TokenFor ActiveRecord::SecureToken ActiveRecord::Store
  ActiveRecord::Serialization ActiveModel::Serializers::JSON ActiveModel::Serialization ActiveRecord::Reflection
  ActiveRecord::NoTouching ActiveRecord::TouchLater ActiveRecord::Transactions ActiveRecord::NestedAttributes
  ActiveRecord::AutosaveAssociation ActiveRecord::SecurePassword ActiveModel::SecurePassword
  ActiveRecord::Associations ActiveRecord::Timestamp ActiveRecord::Callbacks
  ActiveRecord::AttributeMethods::Serialization ActiveRecord::AttributeMethods::Dirty
  ActiveRecord::AttributeMethods::TimeZoneConversion ActiveRecord::AttributeMethods::PrimaryKey
  ActiveRecord::AttributeMethods::Query ActiveRecord::AttributeMethods::BeforeTypeCast
  ActiveRecord::AttributeMethods::Write ActiveRecord::AttributeMethods::Read
  ActiveRecord::Base::GeneratedAssociationMethods ActiveRecord::Base::GeneratedAttributeMethods
  ActiveRecord::AttributeMethods ActiveRecord::Encryption::EncryptableRecord
  ActiveRecord::Locking::Pessimistic ActiveRecord::Locking::Optimistic ActiveRecord::Attributes
  ActiveModel::Validations::Callbacks ActiveModel::Dirty ActiveModel::AttributeMethods
  ActiveModel::Attributes::Normalization ActiveModel::AttributeRegistration ActiveRecord::CounterCache
  ActiveRecord::Validations ActiveRecord::Integration ActiveRecord::AttributeAssignment
  ActiveRecord::Sanitization ActiveRecord::Scoping::Named ActiveRecord::Scoping::Default
  ActiveRecord::Scoping ActiveRecord::Inheritance ActiveRecord::ModelSchema ActiveRecord::ReadonlyAttributes
  ActiveRecord::Persistence ActiveRecord::Core ActiveModel::Access ActiveModel::API
  ActiveModel::AttributeAssignment ActiveModel::ForbiddenAttributesProtection ActiveModel::Conversion
  ActiveModel::Validations::HelperMethods ActiveSupport::Callbacks ActiveModel::Validations
  ActiveSupport::Dependencies::RequireDependency Object ActiveSupport::ToJsonWithActiveSupportEncoder
  JSON::GeneratorMethods ActiveSupport::Tryable Kernel BasicObject
].freeze
# Public methods of Coupon.new, each with Method#parameters, as a run showed them.
COUPON_METHODS = {
  "id" => [],
  "percent" => [],
  "decrement" => [[:req, :attribute], [:opt, :by]],
  "decrement!" => [[:req, :attribute], [:opt, :by], [:key, :touch]],
  "delete" => [],
  "destroy" => [],
  "destroy!" => [],
  "increment" => [[:req, :attribute], [:opt, :by]],
  "increment!" => [[:req, :attribute], [:opt, :by], [:key, :touch]],
  "toggle" => [[:req, :attribute]],
  "label" => [],
  "clone" => [[:key, :freeze]],
  "define_singleton_method" => [[:rest]],
  "extend" => [[:rest]],
  "itself" => [],
  "tap" => [],
  "yield_self" => [],
  "then" => [],
  "instance_eval" => [[:rest]],
  "instance_exec" => [[:rest]],
  "freeze" => [],
  "inspect" => []
}.freeze
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.blank_slip = new

    RUBY
  ]
}.freeze
CASES = [
  ["blank slip is an unsaved coupon", nil, "Answered[#{COUPON.inspect}, #{COUPON_METHODS.inspect}]", "Coupon.blank_slip"]
].freeze
