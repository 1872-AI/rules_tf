load("@rules_tf//tf/toolchains:tf_toolchain.bzl", _tf_toolchain = "tf_toolchain")
load("@rules_tf//tf/toolchains/terraform:toolchain.bzl", _terraform_declare_toolchain_chunk = "DECLARE_TOOLCHAIN_CHUNK")
load("@rules_tf//tf/toolchains/tofu:toolchain.bzl", _tofu_declare_toolchain_chunk = "DECLARE_TOOLCHAIN_CHUNK")
load("@rules_tf//tf/toolchains/tfdoc:toolchain.bzl", _tfdoc_toolchain = "tfdoc_toolchain")
load("@rules_tf//tf/toolchains/tfdoc:toolchain.bzl", _tfdoc_declare_toolchain_chunk = "DECLARE_TOOLCHAIN_CHUNK")
load("@rules_tf//tf/toolchains/tflint:toolchain.bzl", _tflint_toolchain = "tflint_toolchain")
load("@rules_tf//tf/toolchains/tflint:toolchain.bzl", _tflint_declare_toolchain_chunk = "DECLARE_TOOLCHAIN_CHUNK")

# tofu / terraform / tflint / tfdoc are host tools: they run during the build and emit nothing that
# varies with the target platform. Constraining `target_compatible_with` would make `--platforms`
# co-select the toolchain, which breaks every cross-platform build (a linux exec platform driven from
# a darwin host, or any `--platforms` that isn't the exec platform). Only `exec_compatible_with`
# is meaningful here.
platforms = {
    "linux_amd64": {
        "exec_compatible_with": [
            "@platforms//os:linux",
            "@platforms//cpu:x86_64",
        ],
        "target_compatible_with" : [],
    },
    "linux_arm64":{
        "exec_compatible_with": [
            "@platforms//os:linux",
            "@platforms//cpu:arm64",
        ],
        "target_compatible_with" : [],
    },
    "darwin_amd64":{
        "exec_compatible_with": [
            "@platforms//os:osx",
            "@platforms//cpu:x86_64",
        ],
        "target_compatible_with" : [],
    },
    "darwin_arm64":{
        "exec_compatible_with": [
            "@platforms//os:osx",
            "@platforms//cpu:aarch64",
        ],
        "target_compatible_with" : [],
    },
}


def detect_host_platform(ctx):
    os = ctx.os.name
    if os == "mac os x":
        os = "darwin"
    elif os.startswith("windows"):
        os = "windows"

    arch = ctx.os.arch
    if arch == "aarch64":
        arch = "arm64"
    elif arch == "x86_64":
        arch = "amd64"

    return os, arch


tf_toolchain = _tf_toolchain
tfdoc_toolchain = _tfdoc_toolchain
tflint_toolchain = _tflint_toolchain

_ALIAS_CHUNK = """
alias(
    name = "{name}",
    actual = "@{toolchain_repo}//:runtime",
)
"""

def _declare_toolchains(content, chunk, repos):
    # The repos dict maps a download repo to the platform its binaries were fetched for. Every
    # platform is declared, but only the one that wins resolution is ever fetched: Bazel does not
    # analyze a `toolchain()` rule's `toolchain` attribute until that toolchain is selected.
    for repo in sorted(repos):
        content += chunk.format(
            toolchain_repo = repo,
            platform = repos[repo],
        )
    return content

def _tf_toolchains_impl(ctx):
    content = """
load("@rules_tf//tf:toolchains.bzl", "platforms")
load("@rules_tf//tf:toolchains.bzl", "tfdoc_toolchain")
load("@rules_tf//tf:toolchains.bzl", "tflint_toolchain")
load("@rules_tf//tf:toolchains.bzl", "tf_toolchain")

package(default_visibility = ["//visibility:public"])
    """

    content = _declare_toolchains(content, _tflint_declare_toolchain_chunk, ctx.attr.tflint_repos)
    content = _declare_toolchains(content, _tfdoc_declare_toolchain_chunk, ctx.attr.tfdoc_repos)
    content = _declare_toolchains(content, _terraform_declare_toolchain_chunk, ctx.attr.terraform_repos)
    content = _declare_toolchains(content, _tofu_declare_toolchain_chunk, ctx.attr.tofu_repos)

    # `@tf_toolchains//:tofu` and friends are convenience aliases for running the tool by hand, so
    # they resolve to the host build rather than to whichever platform wins toolchain resolution.
    for name in sorted(ctx.attr.aliases):
        content += _ALIAS_CHUNK.format(
            name = name,
            toolchain_repo = ctx.attr.aliases[name],
        )

    ctx.file( "BUILD.bazel", content, executable = False )

tf_toolchains = repository_rule(
    implementation = _tf_toolchains_impl,
    attrs = {
        "tflint_repos": attr.string_dict(mandatory = True),
        "tfdoc_repos": attr.string_dict(mandatory = True),
        "terraform_repos": attr.string_dict(mandatory = True),
        "tofu_repos": attr.string_dict(mandatory = True),
        "aliases": attr.string_dict(mandatory = True),
    },
)
