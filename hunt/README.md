# Scripts that look for wrong types and false findings

Work files, not for main: leave this commit out of a pull request.
They run only on copies of the fixture shop. The paths are fixed: copy the
folders to `/tmp` (`cp -r hunt/h3 hunt/h4 hunt/h5 hunt/run.sh /tmp`), and set
`CHECKOUT` to the checkout, with the shop's bundle installed.

- `run.sh DIR COMMAND` runs sigfactory from the checkout in DIR.
- `h3/`: one class per form of Ruby or Active Record. `see*.rb` prints the
  written type beside the value the run gives. Run it with `bin/rails runner`.
- `h4/`: controllers with views (`ctl*.rb`, written into `/tmp/shopc` by
  `mk*.rb`; `see*.rb` sends real requests), `zoo.rb` for odd syntax, and
  `sweep.sh GEM`, which looks for crashes on a gem's source from `bin/gem-src`
  in `/tmp/gemsrc`.
- `h5/`: about 750 lines of ordinary right Rails code. `mk.rb DIR` and
  `mk2.rb DIR` write them into a copy of the shop without `app/services`, with
  `shop/application.rb` and `shop/routes.rb` (`routes2.rb` for `mk2.rb`) in
  `config/`, and `Sigfactory.infer_types = true` in `config/sigfactory.rb`.
  Then `rbs` and `check --no-baseline`: each finding is a false one, or a slip
  in the script. `try.sh NAME FILE` tries one controller in a copy of
  `/tmp/shopk`, `rechk.sh NAME...` checks again, and `dbg2.rb` traces Guarded.
