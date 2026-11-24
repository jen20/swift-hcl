import Cty
import HCL
import HCLExtensions
import TestSupport
import Testing

private struct Variable: Equatable {
  let name: String
}

extension Variable: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.label("name", \.name)] }
  init(from fields: HCLDecodedFields<Self>) { name = fields[\.name] }
}

private struct Resource: HCLDecodable {
  let type: String
  let name: String
  let config: any HCLBody
  let dependsOn: any HCLExpression
  static var hclFields: [HCLField<Self>] {
    [
      .label("type", \.type), .label("name", \.name), .remainingBody(\.config),
      .attribute("depends_on", \.dependsOn),
    ]
  }
  init(from fields: HCLDecodedFields<Self>) {
    type = fields[\.type]
    name = fields[\.name]
    config = fields[\.config]
    dependsOn = fields[\.dependsOn]
  }
}

private struct Module: HCLDecodable {
  let name: String
  let providers: any HCLExpression
  static var hclFields: [HCLField<Self>] {
    [.label("name", \.name), .attribute("providers", \.providers)]
  }
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    providers = fields[\.providers]
  }
}

private struct Locals: HCLDecodable {
  let config: any HCLBody
  static var hclFields: [HCLField<Self>] { [.remainingBody(\.config)] }
  init(from fields: HCLDecodedFields<Self>) { config = fields[\.config] }
}

private struct Root: HCLDecodable {
  let variables: [Variable]
  let resources: [Resource]
  let modules: [Module]
  let locals: [Locals]
  static var hclFields: [HCLField<Self>] {
    [
      .block("variable", \.variables), .block("resource", \.resources),
      .block("module", \.modules), .block("locals", \.locals),
    ]
  }
  init(from fields: HCLDecodedFields<Self>) {
    variables = fields[\.variables]
    resources = fields[\.resources]
    modules = fields[\.modules]
    locals = fields[\.locals]
  }
}

private let instanceDecode: HCLSpec = [
  "image_id": .attribute("image_id", as: .string, isRequired: true),
  "instance_type": .attribute("instance_type", as: .string, isRequired: true),
  "tags": .attribute("tags", as: .map(.string)),
]

private let securityGroupDecode: HCLSpec = [
  "ingress": .blockList(
    "ingress",
    content: .object([
      "cidr_block": .attribute("cidr_block", as: .string, isRequired: true)
    ]))
]

/// A function of one string that always returns the text.
private func constantFunction(_ text: String) -> CtyFunction {
  CtyFunction(
    parameters: [CtyFunction.Parameter(type: .string)],
    returning: .string,
    implementation: { _, _ in .string(text) })
}

private let syntaxes: [(String, @Sendable () -> HCLResult<HCLFile>)] = [
  (
    "native syntax",
    { HCLSyntax.parseConfiguration(Array(terraformLikeNativeSyntax.utf8), filename: "config.tf") }
  ),
  (
    "JSON",
    { HCLJSON.parseConfiguration(Array(terraformLikeJSON.utf8), filename: "config.tf.json") }
  ),
]

@Test("TestTerraformLike", arguments: syntaxes)
func terraformLike(name: String, load: @Sendable () -> HCLResult<HCLFile>)
  throws
{
  let (file, parseDiagnostics) = load().pair
  #expect(parseDiagnostics.isEmpty, "unexpected diagnostics during parse: \(parseDiagnostics)")
  let (decoded, diagnostics) = HCLDecoder().decode(Root.self, from: file.body).pair
  #expect(diagnostics.isEmpty, "unexpected diagnostics during root eval: \(diagnostics)")
  guard parseDiagnostics.isEmpty, let root = decoded else { return }
  #expect(root.variables == [Variable(name: "image_id")])
  #expect(root.resources.count == 3)
  guard root.resources.count == 3 else { return }
  let resources = root.resources.sorted { $0.name < $1.name }

  do {
    let r = resources[0]
    #expect(r.type == "happycloud_security_group")
    #expect(r.name == "private")

    // For this one the dynamic block extension is included, since
    // Terraform uses it to generate blocks in resource configuration.
    let forEachContext = try HCLEvaluationContext(variables: [
      "var": .object([
        "extra_private_cidr_blocks": .list([.string("172.16.0.0/12"), .string("169.254.0.0/16")])
      ])
    ])
    let dynamicBody = r.config.expandingDynamicBlocks(in: forEachContext)
    let (config, diagnostics) = securityGroupDecode.decode(dynamicBody).pair
    #expect(diagnostics.isEmpty, "unexpected diagnostics decoding Config: \(diagnostics)")
    let want = try CtyValue.object([
      "ingress": .list([
        .object(["cidr_block": .string("10.0.0.0/8")]),
        .object(["cidr_block": .string("192.168.0.0/16")]),
        .object(["cidr_block": .string("172.16.0.0/12")]),
        .object(["cidr_block": .string("169.254.0.0/16")]),
      ])
    ])
    #expect(config == want, "wrong config\ngot:  \(config.debugDescription)")
  }

  do {
    let r = resources[1]
    #expect(r.type == "happycloud_security_group")
    #expect(r.name == "public")
    let (config, diagnostics) = securityGroupDecode.decode(r.config)
      .pair
    #expect(diagnostics.isEmpty, "unexpected diagnostics decoding Config: \(diagnostics)")
    let want = try CtyValue.object([
      "ingress": .list([.object(["cidr_block": .string("0.0.0.0/0")])])
    ])
    #expect(config == want, "wrong config\ngot:  \(config.debugDescription)")
  }

  do {
    let r = resources[2]
    #expect(r.type == "happycloud_instance")
    #expect(r.name == "test")

    let variables = HCLSpec.attribute("image_id", as: .string).variables(in: r.config)
    try #require(variables.count == 1)
    #expect(variables[0].rootName == "var")

    let context = HCLEvaluationContext(variables: [
      "var": .object(["image_id": .string("image-1234")])
    ])
    let (config, diagnostics) = instanceDecode.decode(r.config, in: context)
      .pair
    #expect(diagnostics.isEmpty, "unexpected diagnostics decoding Config: \(diagnostics)")
    let want = try CtyValue.object([
      "instance_type": .string("z3.weedy"),
      "image_id": .string("image-1234"),
      "tags": .map(["Name": .string("foo"), "Environment": .string("prod")]),
    ])
    #expect(config == want, "wrong config\ngot:  \(config.debugDescription)")

    let (expressions, listDiagnostics) = result(try r.dependsOn.requireStaticElements())
    #expect(listDiagnostics.isEmpty, "unexpected diagnostics extracting depends_on")
    let list = try #require(expressions)
    try #require(list.count == 1)
    let (traversal, traversalDiagnostics) = result(try list[0].requireStaticTraversal())
    #expect(traversalDiagnostics.isEmpty, "unexpected diagnostics decoding depends_on[0]")
    #expect(traversal?.path.count == 1)
    #expect(traversal?.rootName == "happycloud_security_group")
  } catch {
    Issue.record(error)
  }

  do {
    try #require(root.modules.count == 1)
    let module = root.modules[0]
    #expect(module.name == "foo")

    let (pairs, diagnostics) = result(try module.providers.requireStaticPairs())
    #expect(diagnostics.isEmpty, "unexpected diagnostics extracting providers")
    let pair = try #require(pairs?.count == 1 ? pairs?[0] : nil)
    let (keyTraversal, keyDiagnostics) = result(try pair.key.requireStaticTraversal())
    #expect(keyDiagnostics.isEmpty, "unexpected diagnostics extracting providers key")
    let (valueTraversal, valueDiagnostics) = result(try pair.value.requireStaticTraversal())
    #expect(valueDiagnostics.isEmpty, "unexpected diagnostics extracting providers value")

    let key = try #require(keyTraversal)
    let value = try #require(valueTraversal)
    #expect(key.path.isEmpty)
    try #require(value.path.count == 1)
    #expect(key.rootName == "null")
    #expect(value.rootName == "null")
    if case .attribute(let name, _) = value.path[0] {
      #expect(name == "foo")
    } else {
      Issue.record("wrong value step \(value.path[0]); want an attribute step")
    }
  } catch {
    Issue.record(error)
  }

  do {
    let locals = try #require(root.locals.first)
    let (attributes, diagnostics) = locals.config.attributesOnly().pair
    try #require(!diagnostics.hasErrors, "\(diagnostics)")

    let context = HCLEvaluationContext(functions: [
      "func": constantFunction("func_result"),
      "scoped::func": constantFunction("scoped::func_result"),
    ])

    let result = try #require(attributes["func_result"])
    let (value, valueDiagnostics) = result.expression.evaluate(in: context).pair
    try #require(!valueDiagnostics.hasErrors, "\(valueDiagnostics)")
    #expect(value == .string("func_result"))

    let scopedResult = try #require(attributes["scoped_func_result"])
    let (scopedValue, scopedDiagnostics) = scopedResult.expression.evaluate(in: context).pair
    try #require(!scopedDiagnostics.hasErrors, "\(scopedDiagnostics)")
    #expect(scopedValue == .string("scoped::func_result"))
  } catch {
    Issue.record(error)
  }
}

private let terraformLikeNativeSyntax = """


  variable "image_id" {
  }

  locals {
    func_result        = func("arg")
    scoped_func_result = scoped::func("arg")
  }

  resource "happycloud_instance" "test" {
    instance_type = "z3.weedy"
    image_id      = var.image_id

    tags = {
    "Name" = "foo"
    "${"Environment"}" = "prod"
    }

    depends_on = [
      happycloud_security_group.public,
    ]
  }

  resource "happycloud_security_group" "public" {
    ingress {
      cidr_block = "0.0.0.0/0"
    }
  }

  resource "happycloud_security_group" "private" {
    ingress {
      cidr_block = "10.0.0.0/8"
    }
    ingress {
      cidr_block = "192.168.0.0/16"
    }
    dynamic "ingress" {
      for_each = var.extra_private_cidr_blocks
      content {
        cidr_block = ingress.value
      }
    }
  }

  module "foo" {
    providers = {
      null = null.foo
    }
  }


  """

private let terraformLikeJSON = #"""

  {
    "variable": {
      "image_id": {}
    },
    "locals": {
      "func_result": "${func(\"arg\")}",
  	"scoped_func_result": "${scoped::func(\"arg\")}"
    },
    "resource": {
      "happycloud_instance": {
        "test": {
          "instance_type": "z3.weedy",
          "image_id": "${var.image_id}",
          "tags": {
              "Name": "foo",
              "${\"Environment\"}": "prod"
          },
          "depends_on": [
            "happycloud_security_group.public"
          ]
        }
      },
      "happycloud_security_group": {
        "public": {
          "ingress": {
            "cidr_block": "0.0.0.0/0"
          }
        },
        "private": {
          "ingress": [
            {
              "cidr_block": "10.0.0.0/8"
            },
            {
              "cidr_block": "192.168.0.0/16"
            }
          ],
          "dynamic": {
            "ingress": {
              "for_each": "${var.extra_private_cidr_blocks}",
              "iterator": "block",
              "content": {
                "cidr_block": "${block.value}"
              }
            }
          }
        }
      }
    },
    "module": {
      "foo": {
        "providers": {
          "null": "null.foo"
        }
      }
    }
  }

  """#
