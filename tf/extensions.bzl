load("@rules_tf//tf/toolchains/terraform:toolchain.bzl", "terraform_download")
load("@rules_tf//tf/toolchains/tflint:toolchain.bzl", "tflint_download")
load("@rules_tf//tf/toolchains/tfdoc:toolchain.bzl", "tfdoc_download")
load("@rules_tf//tf/toolchains/tofu:toolchain.bzl", "tofu_download")
load("@rules_tf//tf:toolchains.bzl", "platforms")
load("@rules_tf//tf:toolchains.bzl", "tf_toolchains")
load("@rules_tf//tf:versions.bzl", "TFDOC_VERSION")
load("@rules_tf//tf:versions.bzl", "TFLINT_VERSION")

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

def _repo_name(*, module, tool, index, suffix = ""):
    # Keep the version out of the repository name if possible to prevent unnecessary rebuilds when
    # it changes.
    return "{name}_{version}_download_{tool}_{index}{suffix}".format(
        # "main_" is not a valid module name and thus can't collide.
        name = module.name or "main_",
        version = module.version,
        tool = tool,
        index = index,
        suffix = suffix,
    )

def _tf_repositories(ctx):
    host_detected_os, host_detected_arch = detect_host_platform(ctx)
    host_platform = "{}_{}".format(host_detected_os, host_detected_arch)

    tflint_toolchains = {}
    tfdoc_toolchains = {}
    terraform_toolchains = {}
    tofu_toolchains = {}
    aliases = {}

    for module in ctx.modules:
        for index, version_tag in enumerate(module.tags.download):
            # Declaring every supported platform is what lets toolchain resolution succeed when the
            # exec platform isn't the fetching machine — repository rules only ever run on the host,
            # so a host-only declaration leaves an RBE or cross-compiled build with no candidate.
            # The extra repos cost nothing until one is selected: Bazel fetches a download repo only
            # when the `toolchain()` that names it wins resolution.
            for platform in sorted(platforms):
                platform_os, platform_arch = platform.split("_")

                tf_repo_name = _repo_name(
                    module = module,
                    tool = "tf",
                    index = index,
                    suffix = "_{}".format(platform),
                )
                tfdoc_repo_name = _repo_name(
                    module = module,
                    tool = "tfdoc",
                    index = 0,
                    suffix = "_{}".format(platform),
                )
                tfdoc_download(
                    name = tfdoc_repo_name,
                    version = version_tag.tfdoc_version,
                    os = platform_os,
                    arch = platform_arch,
                )
                tfdoc_toolchains[tfdoc_repo_name] = platform

                tflint_repo_name = _repo_name(
                    module = module,
                    tool = "tflint",
                    index = 0,
                    suffix = "_{}".format(platform),
                )
                tflint_download(
                    name = tflint_repo_name,
                    version = version_tag.tflint_version,
                    os = platform_os,
                    arch = platform_arch,
                )
                tflint_toolchains[tflint_repo_name] = platform

                if version_tag.use_tofu:
                    tofu_download(
                        name = tf_repo_name,
                        version = version_tag.version,
                        os = platform_os,
                        arch = platform_arch,
                        host_os = host_detected_os,
                        host_arch = host_detected_arch,
                        mirror = version_tag.mirror,
                    )
                    tofu_toolchains[tf_repo_name] = platform
                else:
                    terraform_download(
                        name = tf_repo_name,
                        version = version_tag.version,
                        os = platform_os,
                        arch = platform_arch,
                        host_os = host_detected_os,
                        host_arch = host_detected_arch,
                        mirror = version_tag.mirror,
                    )
                    terraform_toolchains[tf_repo_name] = platform

                if platform == host_platform:
                    aliases["tfdoc"] = tfdoc_repo_name
                    aliases["tflint"] = tflint_repo_name
                    aliases["tofu" if version_tag.use_tofu else "terraform"] = tf_repo_name

    tf_toolchains(
        name = "tf_toolchains",
        tflint_repos = tflint_toolchains,
        tfdoc_repos = tfdoc_toolchains,
        terraform_repos = terraform_toolchains,
        tofu_repos = tofu_toolchains,
        aliases = aliases,
    )

_version_tag = tag_class(
    attrs = {
        "use_tofu": attr.bool(default = False),
        "version": attr.string(mandatory = True),
        "tflint_version": attr.string(default = TFLINT_VERSION),
        "tfdoc_version": attr.string(default = TFDOC_VERSION),
        "mirror": attr.string_dict(mandatory = True),
    },
)

tf_repositories = module_extension(
    implementation = _tf_repositories,
    tag_classes = {
        "download": _version_tag,
    },
    # The generated repo set no longer varies with the host, but `tofu_download` still needs the
    # fetching machine's os/arch to pick a binary it can exec while mirroring providers.
    os_dependent = True,
    arch_dependent = True,
)
