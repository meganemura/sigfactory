# frozen_string_literal: true

require "test_helper"

class LocalGemsTest < Minitest::Test
  CACHE = "vendor/cache/kit/lib/price.rb"
  OTHER = "vendor/cache/kit/lib/tax.rb"
  PATH = "vendor/packages/box/lib/box.rb"
  MANUAL = "vendor/manual/lib/manual.rb"
  LOCK = "PATH\n  remote: vendor/packages/box\n  specs:\n    box (1.0)\n"

  def apart(code, extra = {})
    files = { "app/item.rb" => code, CACHE => "class Price; end", OTHER => "class Tax; end",
              MANUAL => "class Manual; end", PATH => "class Box; end",
              "vendor/cache/kit-extra/lib/note.rb" => "class Note; end" }
    Dir.mktmpdir do |dir|
      files.merge(extra).merge("Gemfile.lock" => LOCK + "PATH\n  remote: vendor/cache/kit\n  specs:\n    kit (1.0)\n").each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      app = Sigfactory::Workspace.new(dir)
      files.keys.reject { app.other_texts([]).key?(_1) }.sort
    end
  end

  def test_only_the_library_roots_count
    assert_equal [CACHE, OTHER, PATH], apart("load '#{MANUAL}'")
    assert_equal [OTHER, PATH], apart("load '#{CACHE}'")
    assert_equal [CACHE, OTHER], apart("require_relative '../vendor/packages/box/lib/box'")
    assert_equal [OTHER, PATH], apart("autoload :Price, 'price'")
    assert_equal [PATH], apart("load '#{MANUAL}'", MANUAL => "load '#{CACHE}'", CACHE => "require_relative 'tax'")
  end

  def test_an_unknown_path_keeps_library_code
    ["load ARGV.first", "Kernel.load(file)", "send(:load, name)", "require_relative target",
     "eval(File.read(path))", "Dir['lib/*']; load ENV.fetch('FILE')", "autoload :Price, file",
     "Dir['**/*.rb'].each { |name| load name }"].each do |text|
      assert_empty apart(text), text
    end
    assert_empty apart("require 'box'", PATH => "load file")
  end

  def test_a_kernel_alias_and_repeated_separators_still_load_the_file
    ["loader = Kernel; loader.load '#{CACHE}'", "loader = Kernel; loader.require './#{CACHE}'",
     "load 'vendor//cache/kit/lib/price.rb'", "load 'vendor/./cache///kit/lib/price.rb'",
     "require_relative '../vendor//cache/kit/lib/price'"].each do |code|
      refute_includes apart(code), CACHE, code
    end
    assert_empty apart("loader = Kernel; loader.load file")
  end

  def test_indirect_dispatch_and_path_builders
    ["send('lo' + 'ad', '#{CACHE}')", "Kernel.public_send(ENV.fetch('HOW'), '#{CACHE}')",
     "method(name).call(file)", "__send__(*args)", "load Helper.expand_path('other.rb')",
     "load helper.basename(file)", "load unknown"].each do |code|
      refute_includes apart(code), CACHE, code
    end
  end

  def test_a_link_can_give_a_library_another_name
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.dirname(File.join(root, CACHE)))
      File.write(File.join(root, CACHE), "class Price; end")
      File.symlink("vendor/cache/kit/lib", File.join(root, "jump"))
      ["load 'jump/price.rb'", 'load File.join("jump", %w[pri ce.rb].freeze.join)'].each do |line|
        File.write(File.join(root, "app.rb"), line)
        app = Sigfactory::Workspace.new(root)
        def app.local_gems = ["vendor/cache/kit/"]
        assert_includes app.other_texts([]), CACHE
      end
    end
  end

  def test_a_dynamic_send_can_load_even_a_new_file
    assert_empty apart("file = input; send(operation, file.path)")
    assert_empty apart("Tempfile.create do |file|; file = input; send(operation, file.path); end")
    assert_empty apart("Tempfile.create do |file|; send(operation, file.path); end")
    ["f.write(File.read('#{CACHE}')); f.flush", "f.reopen('#{CACHE}', 'r')",
     "def f.path = '#{CACHE}'"].each do |setup|
      assert_empty apart("Tempfile.create { |f| #{setup}; Kernel.public_send(ENV.fetch('HOW'), f.path) }")
    end
    assert_equal [CACHE, OTHER, PATH], apart("true", "app/show.erb" => '<form method="post">')
    assert_empty apart("true", "app/show.erb" => '<form method="post"><% send(name, file) %>')
  end

  def test_an_unresolved_send_preserves_the_prior_installation_boundary
    Dir.mktmpdir do |dir|
      root = "vendor/bundle/ruby/4.0.0/gems/kit-1.0/"
      path = "#{root}lib/price.rb"
      FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
      File.write(File.join(dir, path), "class Price; end")
      ["send(name, file)", "load '#{path}'"].each do |code|
        File.write(File.join(dir, "app.rb"), code)
        app = Sigfactory::Workspace.new(dir)
        app.define_singleton_method(:local_gems) { [root] }
        assert_equal code.start_with?("load"), app.other_texts([]).key?(path)
      end
    end
  end

  def test_written_paths_into_a_bundle_store
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.dirname(File.join(dir, CACHE)))
      File.write(File.join(dir, CACHE), "class Price; end")
      File.symlink("lib", File.join(dir, "vendor/cache/kit/linked"))
      ['load "vendor/cache/kit/lib/" "price.rb"', 'require_relative "vendor/cache/kit/lib/" "price"',
       'load "vendor/cache/" + "kit/lib/price.rb"', 'load File.join("vendor", "cache", "kit", "lib", "price.rb")',
       'load "#{__dir__}/vendor/cache/kit/lib/price.rb"', 'load "vendor/cache/kit/linked/" "price.rb"'].each do |line|
        File.write(File.join(dir, "app.rb"), line)
        app = Sigfactory::Workspace.new(dir)
        def app.local_gems = ["vendor/cache/kit/"]
        assert_includes app.other_texts([]), CACHE, line
      end
    end
  end

  def test_installed_gems_and_their_direct_loads
    path = "vendor/bundle/ruby/4.0.0/gems/kit-1.0/lib/price.rb"
    files = [path]
    loaded = ->(code) { Sigfactory::ToolFiles.loaded_gems(files, { "app/item.rb" => code }, Sigfactory::Workspace::INSTALLED_GEMS) }
    assert_empty loaded.("require 'price'")
    assert_equal files, loaded.("load '#{path}'")
    assert_equal files, loaded.("require_relative '../#{path}'")
    assert_equal files, loaded.("load ARGV.first")
  end

  def test_computed_paths_keep_all_candidates
    all = [CACHE, OTHER, PATH]
    assert_empty apart('load Gem.bin_path("clip", "clip")')
    assert_empty apart('load Gem.bin_path(name, "clip")')
    assert_empty apart('module Gem; def self.bin_path(*) = "price.rb"; end; load Gem.bin_path("clip", "clip")')
    assert_empty apart('load "vendor/cache/kit/../kit/lib/#{File.basename(ENV.fetch(\'SOURCE\'))}"')
    assert_empty apart('load "vendor/cache/kit/lib/../lib/#{File.basename(path)}"')
    assert_empty apart('require "support/#{File.basename(path)}"')
    assert_empty apart('require "kit/lib/#{File.basename(path)}"')
    assert_empty apart('require "support/#{path}"')
    assert_equal all, apart('require_relative "price"')
    assert_empty apart("true", "app/show.erb" => "<% load name %>")
    assert_equal all, apart("true", "app/show.erb" => "<%# load name %>")
  end

  def test_the_path_alone_is_no_evidence
    Dir.mktmpdir do |dir|
      [CACHE, MANUAL, PATH].each do |path|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "class Box; def price = 1; end")
      end
      assert_equal [CACHE, MANUAL, PATH], Sigfactory::Workspace.new(dir).other_texts([]).keys.sort
    end
  end

  # Bundler changes the active specs and load path for the whole process.
  def test_bundler_selects_the_cached_copy_as_a_library
    Dir.mktmpdir do |dir|
      %w[parts/kit vendor/cache/kit].each do |folder|
        root = File.join(dir, folder)
        FileUtils.mkdir_p(File.join(root, "lib"))
        File.write(File.join(root, "kit.gemspec"), <<~GEM)
          Gem::Specification.new do |s|
            s.name = "kit"
            s.version = "1.0"
            s.authors = ["A"]
            s.summary = "Kit"
            s.files = ["lib/price.rb"]
          end
        GEM
        File.write(File.join(root, "lib/price.rb"), "class Price; def amount = 1; end")
      end
      FileUtils.touch(File.join(dir, "vendor/cache/kit/.bundlecache"))
      File.write(File.join(dir, "Gemfile"), 'gem "kit", path: "parts/kit", require: false')
      script = <<~'CODE'
        require "sigfactory"
        require "sigfactory/reflect"
        require "bundler"
        Bundler.with_unbundled_env do
          Bundler.reset!
          ENV["BUNDLE_GEMFILE"] = File.expand_path("Gemfile")
          ENV["BUNDLE_FROZEN"] = "false"
          Bundler.setup
          root = File.realpath(".")
          gem = Gem.loaded_specs.fetch("kit").full_gem_path
          abort "not a library" unless Sigfactory::Reflect.library_folders(root).include?(gem)
          cached = "vendor/cache/kit/lib/price.rb"
          abort "wrong copy" unless gem == File.join(root, "vendor/cache/kit")
          abort "foreign bundle" unless Sigfactory::Workspace.new("parts").local_gems.empty?
          pieces = %w[vendor cache kit lib price.rb]
          expressions = pieces.each_index.flat_map do |first|
            (first...pieces.size).map do |last|
              nested = pieces.dup
              nested[first..last] = [pieces[first..last]]
              "File.join(#{nested.map(&:inspect).join(',')})"
            end
          end
          expressions.concat(['File.join(%w[vendor cache kit lib price.rb])',
                              'File.join(*%w[vendor cache kit lib price.rb])',
                              'File.join("vendor", ["cache", ["kit", "lib"]], "price.rb")',
                              '%w[vendor cache kit lib price.rb].join("/")',
                              '"vendor/cache/kit/" "lib/price.rb"', '"vendor/cache/kit/lib/price.rb"'])
          expressions.concat(['File.join(%w[vendor cache] + %w[kit lib price.rb])',
                              'File.join(*(%w[vendor cache] + %w[kit lib price.rb]))',
                              '(%w[vendor cache] + %w[kit lib price.rb]).join("/")',
                              'File.join(%w[vendor cache kit lib].push("price.rb"))',
                              'File.join(%w[vendor cache kit lib] << "price.rb")',
                              'File.join(%w[vendor cache kit lib price.rb].map(&:itself))'])
          expressions.concat([%q{["vendor/cache/kit/lib/", %w[pri ce.rb]].join},
                              %q{["vendor/cache/kit/lib/", [["pri", "ce.rb"]]].join("")},
                              %q{["vendor/cache/kit/lib/", %w[pri ce.rb]].flatten.join},
                              %q{["vendor/cache/kit/lib/", %w[pri ce.rb]] * ""},
                              %q{File.join("vendor", "cache", "kit", "lib", %w[pri ce.rb].freeze.join)}])
          directories = ['"./vendor/cache/kit/lib"', '"vendor/cache/kit/lib"', '"vendor//cache/kit/./lib"',
                         'File.join(%w[vendor cache kit lib])', 'File.expand_path("vendor/cache/kit/lib", __dir__)',
                         '"vendor/cache/kit/lib/../lib"', 'File.join("vendor", "cache", "kit", "lib")']
          filenames = ['%w[pri ce.rb].freeze.join', 'File.basename("price.rb.example", ".example")',
                       '"price.%s" % "rb"', '%w[ce.rb pri].reverse.join', '"PRICE.RB".downcase',
                       '"price.rb".dup', '"price.rb".freeze', '"price" + ".rb"', '"pri" << "ce.rb"', '"price.rb"']
          expressions.concat(directories.product(filenames).map { |dir, name| "File.join(#{dir}, #{name})" })
          missing = expressions.product(%w[load require_relative]).reject do |expr, method|
            File.write("app.rb", "#{method} #{expr}")
            Sigfactory::Workspace.new(root).other_texts([]).key?(cached)
          end
          abort "missed #{missing.size} paths: #{missing.first}" unless missing.empty?
          File.symlink("lib", "vendor/cache/kit/linked")
          ["", "load 'vendor/cache/kit/linked/price.rb'", "require_relative 'vendor/cache/kit/linked/price'", "loader = Kernel; loader.load 'vendor/cache/kit/lib/price.rb'", "load 'vendor//cache/kit/lib/price.rb'", "load '#{cached}'", "load ARGV.first"].each do |source|
            File.write("app.rb", source)
            files = Sigfactory::Workspace.new(root).other_texts([])
            abort "lost checkout" unless files.key?("parts/kit/lib/price.rb")
            abort "wrong files for #{source}" unless files.key?(cached) == source.include?("vendor/")
          end
        end
      CODE
      out, status = Open3.capture2e(RbConfig.ruby, "-I#{Shop::LIB}", "-e", script, chdir: dir)
      assert status.success?, out
    end
  end
end
