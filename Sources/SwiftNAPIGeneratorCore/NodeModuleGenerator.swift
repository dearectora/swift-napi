import Foundation
import SwiftParser
import SwiftSyntax

public struct NodeExport: Equatable, Sendable {
    public let name: String
    public let parameters: [NodeExportParameter]
    public let returnType: String

    public init(
        name: String,
        parameters: [NodeExportParameter] = [],
        returnType: String = "Void"
    ) {
        self.name = name
        self.parameters = parameters
        self.returnType = returnType
    }
}

public struct NodeExportParameter: Equatable, Sendable {
    public let name: String
    public let type: String

    public init(name: String, type: String) {
        self.name = name
        self.type = type
    }
}

public struct NodeStructure: Equatable, Sendable {
    public let name: String
    public let fields: [NodeStructureField]

    public init(name: String, fields: [NodeStructureField]) {
        self.name = name
        self.fields = fields
    }
}

public struct NodeStructureField: Equatable, Sendable {
    public let name: String
    public let type: String

    public init(name: String, type: String) {
        self.name = name
        self.type = type
    }
}

public enum NodeModuleGeneratorError: Error, CustomStringConvertible, Equatable {
    case duplicateExport(String)
    case duplicateStructure(String)
    case unsupportedType(String)

    public var description: String {
        switch self {
        case .duplicateExport(let name):
            return "More than one @NodeFunction exports the name '\(name)'"
        case .duplicateStructure(let name):
            return "More than one struct is named '\(name)'"
        case .unsupportedType(let type):
            return "Cannot generate TypeScript for unsupported Swift type '\(type)'"
        }
    }
}

public struct NodeModuleGenerator {
    public init() {}

    public func exports(in source: String) -> [NodeExport] {
        let sourceFile = Parser.parse(source: source)
        return sourceFile.statements.compactMap { statement in
            guard
                let function = statement.item.as(FunctionDeclSyntax.self),
                function.attributes.containsNodeFunction
            else {
                return nil
            }

            let parameters = function.signature.parameterClause.parameters.enumerated().map {
                index,
                parameter in
                let declaredName = parameter.secondName?.text ?? parameter.firstName.text
                return NodeExportParameter(
                    name: declaredName == "_" ? "argument\(index)" : declaredName,
                    type: parameter.type.trimmedDescription
                )
            }
            return NodeExport(
                name: function.name.text,
                parameters: parameters,
                returnType: function.signature.returnClause?.type.trimmedDescription ?? "Void"
            )
        }
    }

    public func discoverExports(sources: [String]) throws -> [NodeExport] {
        let exports = sources.flatMap(exports(in:))
        var seen = Set<String>()
        for export in exports where !seen.insert(export.name).inserted {
            throw NodeModuleGeneratorError.duplicateExport(export.name)
        }
        return exports
    }

    public func structures(in source: String) -> [NodeStructure] {
        let sourceFile = Parser.parse(source: source)
        return sourceFile.statements.compactMap { statement in
            guard let declaration = statement.item.as(StructDeclSyntax.self) else {
                return nil
            }
            let fields = declaration.memberBlock.members.compactMap { member -> NodeStructureField? in
                guard
                    let variable = member.decl.as(VariableDeclSyntax.self),
                    !variable.modifiers.contains(where: { $0.name.text == "static" }),
                    variable.bindings.count == 1,
                    let binding = variable.bindings.first,
                    binding.accessorBlock == nil,
                    let identifier = binding.pattern.as(IdentifierPatternSyntax.self),
                    let annotation = binding.typeAnnotation
                else {
                    return nil
                }
                return NodeStructureField(
                    name: identifier.identifier.text,
                    type: annotation.type.trimmedDescription
                )
            }
            return NodeStructure(name: declaration.name.text, fields: fields)
        }
    }

    public func discoverStructures(sources: [String]) throws -> [NodeStructure] {
        let structures = sources.flatMap(structures(in:))
        var seen = Set<String>()
        for structure in structures where !seen.insert(structure.name).inserted {
            throw NodeModuleGeneratorError.duplicateStructure(structure.name)
        }
        return structures
    }

    public func generateModule(sources: [String]) throws -> String {
        renderRegistry(exports: try discoverExports(sources: sources))
    }

    public func generateTypeScriptModule(
        sources: [String],
        addonFileName: String
    ) throws -> String {
        let exports = try discoverExports(sources: sources)
        let structures = try discoverStructures(sources: sources)
        let structuresByName = Dictionary(uniqueKeysWithValues: structures.map { ($0.name, $0) })
        let referencedStructures = try referencedStructures(
            from: exports,
            structures: structures,
            structuresByName: structuresByName
        )
        let interfaces = try referencedStructures.map { structure in
            let fields = try structure.fields.map { field in
                "    \(field.name): \(try typescriptType(for: field.type, structures: structuresByName));"
            }.joined(separator: "\n")
            return """
            export interface \(structure.name) {
            \(fields)
            }
            """
        }.joined(separator: "\n\n")
        let methods = try exports.map { export in
            let parameters = try export.parameters.map { parameter in
                "\(parameter.name): \(try typescriptType(for: parameter.type, structures: structuresByName))"
            }.joined(separator: ", ")
            return "    \(export.name)(\(parameters)): \(try typescriptType(for: export.returnType, structures: structuresByName));"
        }.joined(separator: "\n")

        let functions = try exports.map { export in
            let declarations = try export.parameters.map { parameter in
                "\(parameter.name): \(try typescriptType(for: parameter.type, structures: structuresByName))"
            }.joined(separator: ", ")
            let arguments = export.parameters.map(\.name).joined(separator: ", ")
            let returnType = try typescriptType(for: export.returnType, structures: structuresByName)
            return """
            export function \(export.name)(\(declarations)): \(returnType) {
                return nativeAddon.\(export.name)(\(arguments));
            }
            """
        }.joined(separator: "\n\n")

        return """
        // Generated by SwiftNAPIGenerator. Do not edit.
        import { createRequire } from "node:module";

        \(interfaces)

        type NativeAddon = {
        \(methods)
        };

        const require = createRequire(import.meta.url);
        const nativeAddon = require("./\(addonFileName)") as NativeAddon;

        \(functions)

        export default nativeAddon;

        """
    }

    public func generatePackageJSON(
        packageName: String,
        version: String,
        addonFileName: String
    ) throws -> String {
        let object: [String: Any] = [
            "name": packageName,
            "version": version,
            "type": "module",
            "main": "./index.ts",
            "types": "./index.ts",
            "exports": [".": "./index.ts"],
            "files": ["index.ts", addonFileName]
        ]
        let data = try JSONSerialization.data(
            withJSONObject: object,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        return String(decoding: data, as: UTF8.self) + "\n"
    }

    public func renderRegistry(exports: [NodeExport]) -> String {
        let registrations = exports.enumerated().map { index, export in
            """
                var function\(index): napi_value?
                let status\(index) = "\(export.name)".withCString { name in
                    napi_create_function(
                        env,
                        name,
                        \(export.name.utf8.count),
                        __node_\(export.name),
                        nil,
                        &function\(index)
                    )
                }
                guard status\(index) == napi_ok, let function\(index) else { return nil }
                _ = "\(export.name)".withCString { name in
                    napi_set_named_property(env, exports, name, function\(index))
                }
            """
        }.joined(separator: "\n\n")

        return """
        // Generated by SwiftNAPIGenerator. Do not edit.
        import SwiftNAPI

        @_cdecl("napi_register_module_v1")
        public func __nodeRegisterModule(
            _ env: napi_env?,
            _ exports: napi_value?
        ) -> napi_value? {
        \(registrations)
            return exports
        }

        """
    }

    private func typescriptType(
        for swiftType: String,
        structures: [String: NodeStructure]
    ) throws -> String {
        switch swiftType {
        case "String":
            return "string"
        case "Bool":
            return "boolean"
        case "Int", "Int32", "Int64", "UInt32", "Double", "Float":
            return "number"
        case "Void", "()":
            return "void"
        default:
            if structures[swiftType] != nil {
                return swiftType
            }
            throw NodeModuleGeneratorError.unsupportedType(swiftType)
        }
    }

    private func referencedStructures(
        from exports: [NodeExport],
        structures: [NodeStructure],
        structuresByName: [String: NodeStructure]
    ) throws -> [NodeStructure] {
        var referenced = Set<String>()
        var pending = exports.flatMap { export in
            export.parameters.map(\.type) + [export.returnType]
        }

        while let type = pending.popLast() {
            switch type {
            case "String", "Bool", "Int", "Int32", "Int64", "UInt32", "Double", "Float",
                 "Void", "()":
                continue
            default:
                guard let structure = structuresByName[type] else {
                    throw NodeModuleGeneratorError.unsupportedType(type)
                }
                if referenced.insert(type).inserted {
                    pending.append(contentsOf: structure.fields.map(\.type))
                }
            }
        }

        return structures.filter { referenced.contains($0.name) }
    }
}

private extension AttributeListSyntax {
    var containsNodeFunction: Bool {
        contains { element in
            guard let attribute = element.as(AttributeSyntax.self) else {
                return false
            }
            let name = attribute.attributeName.trimmedDescription
            return name == "NodeFunction" || name.hasSuffix(".NodeFunction")
        }
    }
}
