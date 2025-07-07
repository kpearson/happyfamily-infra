# Simple Test Review MCP Server

A minimal MCP server that provides file review functionality for test files.

## Installation

```bash
npm install
npm run build
```

## Usage

The server provides one tool:

- `review_test_file` - Takes a file path and context, returns a structured review prompt

## Configuration

Add to your Claude Desktop config:

```json
{
  "mcpServers": {
    "test-review": {
      "command": "node",
      "args": ["/path/to/mcp-server/dist/index.js"]
    }
  }
}
```