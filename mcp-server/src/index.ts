#!/usr/bin/env node

import { Server } from '@modelcontextprotocol/sdk/server/index.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import {
  CallToolRequestSchema,
  ListToolsRequestSchema,
} from '@modelcontextprotocol/sdk/types.js';
import { readFileSync, existsSync } from 'fs';

class SimpleTestReviewServer {
  private server: Server;

  constructor() {
    this.server = new Server(
      {
        name: 'test-review',
        version: '1.0.0',
      },
      {
        capabilities: {
          tools: {},
        },
      }
    );

    this.setupToolHandlers();
  }

  private setupToolHandlers() {
    this.server.setRequestHandler(ListToolsRequestSchema, async () => {
      return {
        tools: [
          {
            name: 'review_test_file',
            description: 'Review a test file and provide architectural feedback',
            inputSchema: {
              type: 'object',
              properties: {
                filePath: {
                  type: 'string',
                  description: 'Full path to the test file to review'
                },
                context: {
                  type: 'string',
                  description: 'Context about what feature/functionality is being tested'
                }
              },
              required: ['filePath', 'context']
            }
          }
        ]
      };
    });

    this.server.setRequestHandler(CallToolRequestSchema, async (request) => {
      const { name, arguments: args } = request.params;

      if (name === 'review_test_file') {
        return await this.reviewTestFile(args?.filePath as string, args?.context as string);
      }

      throw new Error(`Unknown tool: ${name}`);
    });
  }

  private async reviewTestFile(filePath: string, context: string) {
    if (!filePath || !context) {
      return {
        content: [{
          type: 'text',
          text: 'Error: filePath and context are required'
        }]
      };
    }

    if (!existsSync(filePath)) {
      return {
        content: [{
          type: 'text',
          text: `Error: File not found at ${filePath}`
        }]
      };
    }

    try {
      const fileContent = readFileSync(filePath, 'utf-8');
      
      const reviewPrompt = `Please review this test file for architectural soundness and completeness.

**File:** ${filePath}
**Context:** ${context}

**Test File Content:**
\`\`\`
${fileContent}
\`\`\`

Please provide a structured review with:
1. **Overall Assessment** (approved/needs-changes/major-concerns)
2. **Strengths** of the current test design
3. **Issues** found (categorize by severity: critical/high/medium/low)
4. **Missing Edge Cases** that should be tested
5. **Scope Assessment** (is scope appropriate or expanded?)
6. **Recommendations** for improvement

Focus on architectural concerns, test completeness, and whether the scope matches the stated context.`;

      return {
        content: [{
          type: 'text',
          text: reviewPrompt
        }]
      };
    } catch (error) {
      return {
        content: [{
          type: 'text',
          text: `Error reading file: ${error instanceof Error ? error.message : 'Unknown error'}`
        }]
      };
    }
  }

  async start() {
    const transport = new StdioServerTransport();
    await this.server.connect(transport);
    console.error('Simple Test Review MCP Server running on stdio');
  }
}

const server = new SimpleTestReviewServer();
server.start().catch(console.error);