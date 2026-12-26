# frozen_string_literal: true

require "test_helper"

# What the app says of itself, where its files are unlike a new Rails app's.
class StartedAppsTest < Minitest::Test
  def test_an_app_whose_bin_rails_is_a_shell_script
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "bin/rails"), "#!/bin/sh\nexec docker compose run web rails \"$@\"\n")
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      assert_includes Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json")).models.map(&:name), "Order"
    end
  end

  STRINGS = {
    # The methods of the string are the class's own.
    "app/models/form_sizes.rb" => <<~'RUBY',
      class FormSizes
        %i[wide narrow].each do |size|
          class_eval <<~CODE, __FILE__, __LINE__ + 1
            def #{size}?
              @size == :#{size}
            end
            private def #{size}_only
              5
            end
          CODE
        end
        %w[one two].each do |size|
          class_eval <<~CODE
            def self.#{size}
              new
            end
          CODE
        end
      end
    RUBY
    # A value that holds the name of another class, and a class with no name.
    "app/models/form_marks.rb" => <<~'RUBY'
      class FormMarks
        ["mark", "(Order).marked"].each do |name|
          class_eval <<~CODE, __FILE__, __LINE__ + 1
            def #{name}
              5
            end
          CODE
        end
        class_eval <<~CODE, __FILE__, __LINE__ + 1
          #{"MADE = Class.new { def stamp = 5 }.new"}
        CODE
      end
    RUBY
  }.freeze

  def test_the_app_says_whose_the_methods_of_a_string_are
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      STRINGS.each { |path, text| Probe.write(dir, path, text) }
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, out + err
      made = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json")).evaluations
      assert_equal({ "app/models/form_marks.rb:3" => ["FormMarks", "Order."], "app/models/form_sizes.rb:13" => ["FormSizes."], "app/models/form_sizes.rb:3" => ["FormSizes"] }, made)
    end
  end
end
