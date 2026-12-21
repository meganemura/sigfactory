# frozen_string_literal: true

require "active_support"
require "active_support/current_attributes"

module ReaderTest
  def self.install
    const_set(:Current, Class.new(ActiveSupport::CurrentAttributes))
    Current.attribute :user
    Current
  end
end

original = ReaderTest.install
raise unless original.user.nil?
original.user = 1
raise unless original.user == 1
instance = original.instance
reader = original.instance_method(:user)
delegate = original.method(:user)
def instance.user = "override"
raise unless original.user == "override"
raise unless original.instance_method(:user) == reader && original.method(:user) == delegate
instance.singleton_class.remove_method(:user)
raise unless original.user == 1

ReaderTest.send(:remove_const, :Current)
replacement = ReaderTest.install
raise if replacement.equal?(original)
raise unless replacement.instance.equal?(instance) && replacement.user == 1
ActiveSupport::CurrentAttributes.clear_all
raise unless replacement.instance.instance_of?(replacement) && replacement.user.nil?
puts ActiveSupport.version
