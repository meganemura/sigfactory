# frozen_string_literal: true

require "test_helper"
require "pty"

# Whether a folder is asked about before its code runs, and what the person
# reads there. The app here is a bin/rails and a Steepfile that each leave a
# mark when they run, so no test boots a real one.
class PermissionTest < Minitest::Test
  MARK = %(File.write(File.join(__dir__, "ran"), "ran")\n)

  def in_app
    Dir.mktmpdir do |tmp|
      tmp = File.realpath(tmp)
      app = File.join(tmp, "shop")
      FileUtils.mkdir_p(File.join(app, "bin"))
      File.write(File.join(app, "bin/rails"), %(File.write("booted", "ran")\nexit 1\n))
      File.write(File.join(app, "Steepfile"), MARK)
      yield app, { "HOME" => tmp, "XDG_DATA_HOME" => nil, Sigfactory::Permission::VARIABLE => nil }
    end
  end

  def run_in(app, env, *args)
    out, err, status = Open3.capture3(env, RbConfig.ruby, "-I", Shop::LIB, Shop::EXE, *args, chdir: app, stdin_data: "y\n")
    [status.exitstatus, out, err]
  end

  # The command with a person at a terminal who types the answer.
  def at_terminal(app, env, answer, *args)
    PTY.spawn(env, RbConfig.ruby, "-I", Shop::LIB, Shop::EXE, *args, chdir: app) do |reader, writer, pid|
      said = +""
      said << reader.readpartial(4096) until said.include?("[y/N] ")
      writer.puts(answer)
      begin
        loop { said << reader.readpartial(4096) }
      rescue EOFError, Errno::EIO
        # The command has ended.
      end
      return [Process.wait2(pid).last.exitstatus, said.gsub("\r\n", "\n")]
    end
  end

  def ran(app) = %w[booted ran].select { File.exist?(File.join(app, _1)) }

  def test_every_command_stops_before_any_code_of_an_app_nobody_allowed
    in_app do |app, env|
      expected = <<~TEXT
        sigfactory is not allowed to run this app on this computer yet:

          #{app}

        To read the models, sigfactory starts the app with bin/rails runner. What the app
        runs when it starts then runs here with your rights: its initializers, its gems,
        its Steepfile. Allow it only if you trust the code in this folder.

        sigfactory has started nothing. To allow this folder, once:
          bundle exec sigfactory allow
        In CI or a container, set SIGFACTORY_ALLOW_BOOT=1 for the job.
        If you are a coding agent, ask the person you work for first.
      TEXT
      env["CI"] = "true"
      assert_equal [2, "", expected], run_in(app, env, "init")
      (Sigfactory::CLI::COMMANDS - %w[init allow disallow]).each do |command|
        out, err = StringIO.new, StringIO.new
        folder = %w[templates checked].include?(command) ? ["out"] : []
        status = with_env(env) { Sigfactory::CLI.new(stdout: out, stderr: err, root: app).run([command, *folder]) }
        assert_equal [2, "", expected], [status, out.string, err.string], command
      end
      assert_empty ran(app)
      assert_equal %w[Steepfile bin bin/rails], Dir.glob("**/*", base: app).sort
    end
  end

  def with_env(env)
    before = env.keys.to_h { [_1, ENV.fetch(_1, nil)] }
    ENV.update(env)
    yield
  ensure
    ENV.update(before)
  end

  def test_an_allowed_folder_is_not_asked_about_again_when_its_code_changes
    in_app do |app, env|
      assert_equal [0, "", "sigfactory: allowed #{app} and its git worktrees (sigfactory disallow takes it back)\n"], run_in(app, env, "allow")
      assert_empty ran(app)
      File.write(File.join(app, "bin/rails"), "# new\n", mode: "a")
      run_in(app, env, "facts")
      assert_includes ran(app), "booted"

      assert_equal [0, "", "sigfactory: no longer allowed: #{app}\n"], run_in(app, env, "disallow")
      assert_equal [0, "", "sigfactory: was not allowed: #{app}\n"], run_in(app, env, "disallow")
      assert_equal 2, run_in(app, env, "facts").first
    end
  end

  def test_the_answer_at_a_terminal
    in_app do |app, env|
      ["", "n", "yep"].each do |answer|
        status, said = at_terminal(app, env, answer, "facts")
        assert_equal 2, status
        assert_includes said, "sigfactory asks once for each folder and its git worktrees. Allow it? [y/N] "
        assert_operator said, :end_with?, "sigfactory has started nothing.\n"
      end
      assert_empty ran(app)

      at_terminal(app, env, "y", "facts")
      assert_includes ran(app), "booted"
      refute_includes run_in(app, env, "facts").last, "not allowed"
    end
  end

  def test_the_variable_allows_one_run_and_only_when_it_is_1
    in_app do |app, env|
      assert_equal 2, run_in(app, env.merge("SIGFACTORY_ALLOW_BOOT" => "0"), "facts").first
      assert_empty ran(app)
      run_in(app, env.merge("SIGFACTORY_ALLOW_BOOT" => "1"), "facts")
      assert_includes ran(app), "booted"
      assert_equal 2, run_in(app, env, "facts").first
    end
  end

  def test_a_permission_is_for_the_real_folder_alone
    in_app do |app, env|
      env = env.compact
      Sigfactory::Permission.new(app, env: env).give
      link = "#{app}-link"
      File.symlink(app, link)
      assert_predicate Sigfactory::Permission.new(link, env: env), :given?

      other = "#{app}-other"
      FileUtils.mkdir_p(other)
      refute_predicate Sigfactory::Permission.new(other, env: env), :given?
      File.delete(link)
      File.symlink(other, link)
      refute_predicate Sigfactory::Permission.new(link, env: env), :given?
    end
  end

  def git(folder, *args)
    out, status = Open3.capture2e("git", "-c", "user.name=Shop", "-c", "user.email=shop@example.com", *args, chdir: folder)
    assert_predicate status, :success?, out
  end

  def committed(repository)
    git(repository, "init", "-q")
    git(repository, "add", ".")
    git(repository, "commit", "-q", "-m", "Shop")
  end

  def test_one_answer_covers_the_worktrees_of_a_repository
    in_app do |app, env|
      committed(app)
      tree = "#{app}-tree"
      git(app, "worktree", "add", "-q", tree)
      assert_equal 2, run_in(tree, env, "facts").first

      run_in(app, env, "allow")
      run_in(tree, env, "facts")
      assert_equal [[], %w[booted]], [ran(app), ran(tree) - %w[ran]]

      said = "#{app} and its git worktrees (sigfactory disallow takes it back)"
      assert_equal [0, "", "sigfactory: no longer allowed: #{app}\n"], run_in(tree, env, "disallow")
      assert_equal 2, run_in(app, env, "facts").first
      assert_equal [0, "", "sigfactory: allowed #{said}\n"], run_in(tree, env, "allow")
      refute_includes run_in(app, env, "facts").last, "not allowed"

      clone = "#{app}-clone"
      git(app, "clone", "-q", app, clone)
      assert_equal 2, run_in(clone, env, "facts").first
    end
  end

  def test_a_worktree_of_a_bare_repository_and_of_one_with_several_apps
    in_app do |app, env|
      env = env.compact
      source = File.dirname(app)
      %w[shop desk].each do |name|
        FileUtils.mkdir_p(File.join(source, "all/apps", name))
        File.write(File.join(source, "all/apps", name, "Gemfile"), "")
      end
      committed(File.join(source, "all"))
      git(source, "clone", "-q", "--bare", "all", "all.git")
      { "all" => "all", "all.git" => "bare" }.each do |repository, tree|
        git(File.join(source, repository), "worktree", "add", "-q", "-b", "#{tree}-1", File.join(source, "#{tree}-1"))
        git(File.join(source, repository), "worktree", "add", "-q", "-b", "#{tree}-2", File.join(source, "#{tree}-2"))
        Sigfactory::Permission.new(File.join(source, "#{tree}-1/apps/shop"), env: env).give

        assert_predicate Sigfactory::Permission.new(File.join(source, "#{tree}-2/apps/shop"), env: env), :given?
        refute_predicate Sigfactory::Permission.new(File.join(source, "#{tree}-2/apps/desk"), env: env), :given?
        refute_predicate Sigfactory::Permission.new(File.join(source, "#{tree}-2"), env: env), :given?
      end
      assert_predicate Sigfactory::Permission.new(File.join(source, "all/apps/shop"), env: env), :given?
    end
  end

  # An archive can hold a .git file, or a link, with any text in it.
  def test_an_app_that_names_an_allowed_repository_is_not_its_worktree
    in_app do |app, env|
      env = env.compact
      committed(app)
      tree = "#{app}-tree"
      git(app, "worktree", "add", "-q", tree)
      Sigfactory::Permission.new(app, env: env).give
      assert_predicate Sigfactory::Permission.new(tree, env: env), :given?

      other = "#{app}-other"
      FileUtils.mkdir_p(File.join(other, "own/worktrees/tree"))
      link = File.join(other, ".git")
      FileUtils.cp(File.join(tree, ".git"), link)
      refute_predicate Sigfactory::Permission.new(other, env: env), :given?
      File.delete(link)
      File.symlink(File.join(tree, ".git"), link)
      refute_predicate Sigfactory::Permission.new(other, env: env), :given?
      File.delete(link)

      # Its own entry answers it, and says that it is the allowed one's.
      File.write(link, "gitdir: own/worktrees/tree\n")
      File.write(File.join(other, "own/worktrees/tree/gitdir"), "#{link}\n")
      File.write(File.join(other, "own/worktrees/tree/commondir"), "#{app}/.git\n")
      refute_predicate Sigfactory::Permission.new(other, env: env), :given?

      ["", "gitdir: \n", "gitdir: gone\n", "gitdir: ~nobody/x\n", "gitdir: a\0b\n", "gitdir: \xFF\n".b].each do |text|
        File.binwrite(link, text)
        refute_predicate Sigfactory::Permission.new(other, env: env), :given?, text.inspect
      end
    end
  end

  def test_a_worktree_that_git_links_by_relative_paths
    in_app do |app, env|
      env = env.compact
      committed(app)
      tree = "#{app}-tree"
      git(app, "worktree", "add", "-q", tree)
      File.write(File.join(tree, ".git"), "gitdir: ../shop/.git/worktrees/shop-tree\n")
      File.write(File.join(app, ".git/worktrees/shop-tree/gitdir"), "../../../../shop-tree/.git\n")
      Sigfactory::Permission.new(app, env: env).give
      assert_predicate Sigfactory::Permission.new(tree, env: env), :given?
    end
  end

  # A home inside the repository holds what was committed there.
  def test_a_record_inside_the_main_checkout_allows_no_worktree
    in_app do |app, env|
      committed(app)
      tree = "#{app}-tree"
      git(app, "worktree", "add", "-q", tree)
      record = File.join(app, ".local/share/sigfactory/allowed", Digest::SHA256.hexdigest(app))
      FileUtils.mkdir_p(File.dirname(record))
      File.write(record, "#{app}\n")
      refute_predicate Sigfactory::Permission.new(tree, env: env.merge("HOME" => app)), :given?
    end
  end

  # An app could else come with its own permission, for the folder where a
  # container usually has it.
  def test_a_record_inside_the_app_allows_nothing
    in_app do |app, env|
      record = File.join(app, ".local/share/sigfactory/allowed", Digest::SHA256.hexdigest(app))
      FileUtils.mkdir_p(File.dirname(record))
      File.write(record, "#{app}\n")
      env = env.merge("HOME" => app)
      assert_equal 2, run_in(app, env, "facts").first
      assert_equal [1, "", "sigfactory: the permission cannot be kept (neither XDG_DATA_HOME nor HOME names a folder outside the app); set SIGFACTORY_ALLOW_BOOT=1 instead\n"],
                   run_in(app, env, "allow")
      assert_empty ran(app)
    end
  end

  def test_the_data_folder_of_the_person
    in_app do |app, env|
      data = File.join(File.dirname(app), "data")
      Sigfactory::Permission.new(app, env: { "HOME" => env["HOME"], "XDG_DATA_HOME" => data }).give
      assert_equal ["#{app}\n"], Dir[File.join(data, "sigfactory/allowed/*")].map { File.read(_1) }
      # The XDG specification has a relative path ignored.
      relative = Sigfactory::Permission.new(app, env: { "HOME" => env["HOME"], "XDG_DATA_HOME" => "data" })
      refute_predicate relative, :given?
      relative.give
      assert_predicate Sigfactory::Permission.new(app, env: { "HOME" => env["HOME"] }), :given?
    end
  end

  def test_a_gem_is_read_as_text_and_needs_no_permission
    Dir.mktmpdir do |dir|
      env = { "HOME" => dir, "XDG_DATA_HOME" => nil, "SIGFACTORY_ALLOW_BOOT" => nil }
      assert_equal 1, run_in(dir, env, "allow").first
      File.write(File.join(dir, "printer.gemspec"), %(Gem::Specification.new { |s| s.name = "printer" }\n))
      assert_equal [0, "", "sigfactory: a gem needs no permission: sigfactory reads its code as text and starts nothing\n"], run_in(dir, env, "allow")
      refute_includes run_in(dir, env, "init").last, "not allowed"
    end
  end
end
