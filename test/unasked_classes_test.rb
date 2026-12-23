# frozen_string_literal: true

require "test_helper"

# The facts are read from the booted app's classes, and a class may answer
# any question in code of its own. One that does must stop nothing.
class UnaskedClassesTest < Minitest::Test
  SETTINGS = {
    "a yes to every name" => "def method_missing(name, *) = nil\n    def respond_to_missing?(*) = true",
    "an error for every name" => "def method_missing(name, *) = raise(name.to_s)\n    def respond_to_missing?(name, *) = raise(name.to_s)",
    "a record that may not be there" => "delegate_missing_to :current\n    def current = Customer.where(name: \"none\").first",
    "a name method of its own" => "def name(locale) = raise(locale.to_s)"
  }.freeze

  def test_a_class_that_answers_in_its_own_way_is_read_as_any_other
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      SETTINGS.each_with_index do |(_, body), index|
        File.write(File.join(dir, "app/models/settings#{index}.rb"), "class Settings#{index}\n  class Plan\n    def total = 1\n  end\n  class << self\n    #{body}\n  end\nend\nclass Settings#{index}::Lower < Settings#{index}\nend\n")
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      SETTINGS.each_with_index do |(way, _), index|
        assert_path_exists File.join(dir, "sig/sigfactory/settings#{index}/plan.rbs"), way
      end
    end
  end

  # The names of Ruby's own questions about a class or module, which an app
  # may give to methods of its own, as a tree does with ancestors.
  QUESTIONS = %w[
    ancestors superclass name constants instance_methods public_instance_methods private_instance_methods protected_instance_methods
    instance_method public_instance_method method methods method_defined? private_method_defined? const_get const_defined? const_source_location
    singleton_class? include? included_modules < <= instance_variable_get to_s respond_to? nil? kind_of? == eql? === frozen? inspect object_id
  ].freeze

  def test_a_class_with_a_method_named_as_a_question_of_rubys_is_read_as_any_other
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      QUESTIONS.each_with_index do |name, index|
        %w[class module].each do |kind|
          File.write(File.join(dir, "app/models/#{kind}#{index}.rb"), "#{kind} #{kind.capitalize}#{index}\n  def total = 1\n\n  class Plan\n    def total = 1\n  end\n  def self.#{name}(of, by, to, at) = raise([of, by, to, at].to_s)\nend\n")
        end
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      QUESTIONS.each_with_index do |name, index|
        %w[class module].each do |kind|
          written = File.read(File.join(dir, "sig/sigfactory/#{kind}#{index}.rbs"))
          assert_includes written, "def self.#{name.match?(/\w/) ? name : "`#{name}`"}: (untyped of, untyped by, untyped to, untyped at)", "#{kind} #{name}"
          assert_includes written, "def total: ()", "#{kind} #{name}"
        end
      end
    end
  end

  # An app with sigfactory in its Gemfile holds every class of it, and one of
  # them gave `nil?` a parameter. The shop's bundle holds no checker, so the
  # files that need one stay out. A model has the reader that Active Storage
  # gives it, and a module has one of the name, so the reading asks every
  # class and module whether that module is among its ancestors.
  def test_an_app_that_loads_sigfactory_is_read_as_any_other
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/initializers/sigfactory.rb"), <<~RUBY)
        module Scans
          def attachment_reflections = {}
        end
        ActiveSupport.on_load(:active_record) { class_attribute :attachment_reflections, default: {} }
        Dir[File.join(#{File.expand_path("../lib/sigfactory", __dir__).inspect}, "*.rb")].sort.each do |path|
          require path unless path.end_with?("/runner.rb")
        rescue LoadError
          File.write(Rails.root.join("tmp/left_out.txt"), "\#{File.basename(path)}\\n", mode: "a")
        end
      RUBY
      FileUtils.mkdir_p(File.join(dir, "tmp"))
      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, err
      assert_equal %w[cli.rb project.rb scarp_project.rb], File.readlines(File.join(dir, "tmp/left_out.txt"), chomp: true).uniq
      models = ->(root) { JSON.parse(File.read(File.join(root, ".sigfactory/facts.json"))).fetch("models").map { _1.fetch("name") } }
      assert_equal models.call(Shop::DIR), models.call(dir)
    end
  end

  # Active Support puts a Module in the place of a constant with a new name,
  # and that one hands every question to the new one and warns, or raises
  # where the app says so. The app's setting stays as it is.
  def test_an_old_name_of_a_constant_is_asked_nothing_and_stays_usable
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/application.rb"), "\nRails.application.configure { config.active_support.deprecation = :raise }\n", mode: "a")
      File.write(File.join(dir, "app/models/purchase.rb"), "Purchase = ActiveSupport::Deprecation::DeprecatedConstantProxy.new(\"Purchase\", \"Order\", ActiveSupport::Deprecation.new)\n")
      File.write(File.join(dir, "config/initializers/old_name.rb"), "ActiveSupport::OldName = ActiveSupport::Deprecation::DeprecatedConstantProxy.new(\"ActiveSupport::OldName\", \"ActiveSupport::Duration\", ActiveSupport::Deprecation.new)\n")
      File.write(File.join(dir, "app/models/till.rb"), "class Till\n  def bought = Purchase.first\n  def tax = Till::Rate.first\n  def range = ActiveSupport::OldName.first\n  Rate = ActiveSupport::Deprecation::DeprecatedConstantProxy.new(\"Till::Rate\", \"Order\", ActiveSupport::Deprecation.new)\n  def sold = Purchased.first\nend\n")
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      _, out, = Shop.sigfactory(dir, "check", "app/models/till.rb")
      assert_equal ["app/models/till.rb:6"], out.scan(%r{^app/models/till\.rb:\d+}).uniq, out
    end
  end
end
