## Pakiderm 3.0.1 (2026-12-03)

* Set `Pakiderm.cache_prefix` at boot to customize or omit the prefix for newly memoized methods.

## Pakiderm 3.0.0 (2026-12-03)

* Support Ruby 3.3.5+. Put `memoize` directly above a method definition.
* Compile readers into direct ivar access at load time rather than prepending wrappers. Preserve visibility, source lines, and independent caches for memoized overrides.
* Named declarations now require an existing, local, source-backed `def`. See the README for migration notes and unsupported forms.

## Pakiderm 2.0.1 (2021-02-24) ##

*   Remove `ruby_version` restriction from gemspec to allow usage in Ruby 3.0.

## Pakiderm 2.0.0 (2017-04-02) ##

*   Use a lighter memoization stragegy based on `instance_variable_defined?`.
*   Remove support for `assignable`; not that useful in practice.
