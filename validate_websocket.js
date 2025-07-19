// Comprehensive WebSocket validation for WandererKills API consolidation
const WebSocket = require('ws');
const { EventEmitter } = require('events');

class PhoenixChannel extends EventEmitter {
  constructor(ws, topic) {
    super();
    this.ws = ws;
    this.topic = topic;
    this.ref = 0;
    this.joinRef = null;
    this.joined = false;
    this.pendingReplies = new Map();
  }

  join(params = {}) {
    this.joinRef = ++this.ref;
    const message = [this.joinRef, this.joinRef, this.topic, "phx_join", params];
    this.send(message);
    return this.waitForReply(this.joinRef);
  }

  push(event, payload = {}) {
    const ref = ++this.ref;
    const message = [this.joinRef, ref, this.topic, event, payload];
    this.send(message);
    return this.waitForReply(ref);
  }

  send(message) {
    console.log(`📤 Sending: ${JSON.stringify(message)}`);
    this.ws.send(JSON.stringify(message));
  }

  waitForReply(ref) {
    return new Promise((resolve, reject) => {
      this.pendingReplies.set(ref, { resolve, reject });
      setTimeout(() => {
        if (this.pendingReplies.has(ref)) {
          this.pendingReplies.delete(ref);
          reject(new Error(`Timeout waiting for reply to ref ${ref}`));
        }
      }, 5000);
    });
  }

  handleMessage(message) {
    const [joinRef, ref, topic, event, payload] = message;
    
    if (event === 'phx_reply' && this.pendingReplies.has(ref)) {
      const { resolve, reject } = this.pendingReplies.get(ref);
      this.pendingReplies.delete(ref);
      
      if (payload.status === 'ok') {
        if (ref === this.joinRef) {
          this.joined = true;
        }
        resolve(payload.response);
      } else {
        reject(new Error(payload.response || 'Request failed'));
      }
    } else {
      this.emit(event, payload);
    }
  }
}

class WebSocketValidator {
  constructor() {
    this.ws = null;
    this.channel = null;
    this.stats = {
      connected: false,
      joined: false,
      killmailsReceived: 0,
      heartbeatsSent: 0,
      errors: [],
      subscriptions: {
        systems: [],
        characters: []
      }
    };
    this.heartbeatInterval = null;
  }

  async connect() {
    console.log('🚀 Connecting to WebSocket server...');
    
    return new Promise((resolve, reject) => {
      this.ws = new WebSocket('ws://localhost:4004/socket/websocket', {
        headers: { 'User-Agent': 'WebSocket-Validator/1.0' }
      });

      this.ws.on('open', () => {
        console.log('✅ Connected to WebSocket server');
        this.stats.connected = true;
        this.setupHeartbeat();
        resolve();
      });

      this.ws.on('message', (data) => {
        try {
          const message = JSON.parse(data.toString());
          console.log(`📥 Received: ${JSON.stringify(message).substring(0, 200)}`);
          
          if (this.channel) {
            this.channel.handleMessage(message);
          }
        } catch (e) {
          console.error('❌ Failed to parse message:', e.message);
          this.stats.errors.push(e.message);
        }
      });

      this.ws.on('error', (error) => {
        console.error('❌ WebSocket error:', error.message);
        this.stats.errors.push(error.message);
        reject(error);
      });

      this.ws.on('close', (code, reason) => {
        console.log(`🔌 WebSocket closed. Code: ${code}, Reason: ${reason}`);
        this.stats.connected = false;
        this.cleanup();
      });
    });
  }

  setupHeartbeat() {
    this.heartbeatInterval = setInterval(() => {
      const ref = Date.now();
      const message = [null, ref, "phoenix", "heartbeat", {}];
      console.log('💓 Sending heartbeat');
      this.ws.send(JSON.stringify(message));
      this.stats.heartbeatsSent++;
    }, 30000);
  }

  async joinChannel() {
    console.log('\n📡 Joining killmails:lobby channel...');
    
    this.channel = new PhoenixChannel(this.ws, 'killmails:lobby');
    
    // Listen for killmail updates
    this.channel.on('killmail_update', (payload) => {
      console.log(`🎯 Killmail update: System ${payload.system_id}, ${payload.killmails?.length || 0} kills, Preload: ${payload.preload}`);
      this.stats.killmailsReceived += payload.killmails?.length || 0;
    });

    this.channel.on('kill_count_update', (payload) => {
      console.log(`📊 Kill count update: System ${payload.system_id}, Count: ${payload.count}`);
    });

    this.channel.on('preload_status', (payload) => {
      console.log(`📦 Preload status:`, payload);
    });

    try {
      const response = await this.channel.join({
        systems: [30000142, 30002187], // Jita and Amarr
        character_ids: [],
        preload: {
          enabled: true,
          since_hours: 1,
          limit_per_system: 5
        }
      });

      console.log('✅ Channel joined successfully!');
      console.log('  Subscription ID:', response.subscription_id);
      console.log('  Subscribed Systems:', response.subscribed_systems);
      this.stats.joined = true;
      this.stats.subscriptions.systems = response.subscribed_systems;
      return response;
    } catch (error) {
      console.error('❌ Failed to join channel:', error.message);
      this.stats.errors.push(`Join failed: ${error.message}`);
      throw error;
    }
  }

  async testSubscriptionManagement() {
    console.log('\n🧪 Testing subscription management...');
    
    const tests = [
      // Test 1: Get current status
      async () => {
        console.log('\n1️⃣ Getting current status...');
        try {
          const status = await this.channel.push('get_status', {});
          console.log('  ✅ Status retrieved:', status);
          return { test: 'get_status', success: true, data: status };
        } catch (error) {
          console.error('  ❌ Failed:', error.message);
          return { test: 'get_status', success: false, error: error.message };
        }
      },

      // Test 2: Add system subscription
      async () => {
        console.log('\n2️⃣ Adding system subscription (Dodixie)...');
        try {
          const result = await this.channel.push('subscribe_systems', { systems: [30000144] });
          console.log('  ✅ System added:', result);
          this.stats.subscriptions.systems = result.subscribed_systems;
          return { test: 'subscribe_systems', success: true, data: result };
        } catch (error) {
          console.error('  ❌ Failed:', error.message);
          return { test: 'subscribe_systems', success: false, error: error.message };
        }
      },

      // Test 3: Add character subscription
      async () => {
        console.log('\n3️⃣ Adding character subscription...');
        try {
          const result = await this.channel.push('subscribe_characters', { character_ids: [95465499] });
          console.log('  ✅ Character added:', result);
          this.stats.subscriptions.characters = result.subscribed_characters || [];
          return { test: 'subscribe_characters', success: true, data: result };
        } catch (error) {
          console.error('  ❌ Failed:', error.message);
          return { test: 'subscribe_characters', success: false, error: error.message };
        }
      },

      // Test 4: Remove system subscription
      async () => {
        console.log('\n4️⃣ Removing system subscription (Jita)...');
        try {
          const result = await this.channel.push('unsubscribe_systems', { systems: [30000142] });
          console.log('  ✅ System removed:', result);
          this.stats.subscriptions.systems = result.subscribed_systems;
          return { test: 'unsubscribe_systems', success: true, data: result };
        } catch (error) {
          console.error('  ❌ Failed:', error.message);
          return { test: 'unsubscribe_systems', success: false, error: error.message };
        }
      },

      // Test 5: Remove character subscription
      async () => {
        console.log('\n5️⃣ Removing character subscription...');
        try {
          const result = await this.channel.push('unsubscribe_characters', { character_ids: [95465499] });
          console.log('  ✅ Character removed:', result);
          this.stats.subscriptions.characters = result.subscribed_characters || [];
          return { test: 'unsubscribe_characters', success: true, data: result };
        } catch (error) {
          console.error('  ❌ Failed:', error.message);
          return { test: 'unsubscribe_characters', success: false, error: error.message };
        }
      }
    ];

    const results = [];
    for (const test of tests) {
      const result = await test();
      results.push(result);
      await new Promise(resolve => setTimeout(resolve, 1000)); // Wait between tests
    }

    return results;
  }

  async testLoadHandling() {
    console.log('\n🏋️ Testing concurrent connections...');
    
    const connections = [];
    const connectionCount = 10;
    
    for (let i = 0; i < connectionCount; i++) {
      try {
        const ws = new WebSocket('ws://localhost:4004/socket/websocket');
        await new Promise((resolve, reject) => {
          ws.on('open', resolve);
          ws.on('error', reject);
        });
        
        const channel = new PhoenixChannel(ws, 'killmails:lobby');
        ws.on('message', (data) => {
          try {
            const message = JSON.parse(data.toString());
            channel.handleMessage(message);
          } catch (e) {}
        });
        
        await channel.join({ systems: [30000142 + i], character_ids: [] });
        connections.push({ ws, channel, id: i });
        console.log(`  ✅ Connection ${i + 1}/${connectionCount} established`);
      } catch (error) {
        console.error(`  ❌ Connection ${i + 1} failed:`, error.message);
      }
    }
    
    // Keep connections alive for a bit
    await new Promise(resolve => setTimeout(resolve, 5000));
    
    // Clean up
    console.log('  🧹 Closing test connections...');
    for (const conn of connections) {
      conn.ws.close();
    }
    
    return {
      requested: connectionCount,
      established: connections.length,
      success: connections.length === connectionCount
    };
  }

  cleanup() {
    if (this.heartbeatInterval) {
      clearInterval(this.heartbeatInterval);
      this.heartbeatInterval = null;
    }
  }

  generateReport() {
    console.log('\n📊 VALIDATION REPORT');
    console.log('===================');
    console.log(`✅ WebSocket Connected: ${this.stats.connected}`);
    console.log(`✅ Channel Joined: ${this.stats.joined}`);
    console.log(`📦 Killmails Received: ${this.stats.killmailsReceived}`);
    console.log(`💓 Heartbeats Sent: ${this.stats.heartbeatsSent}`);
    console.log(`🔍 Active System Subscriptions: ${this.stats.subscriptions.systems.join(', ') || 'None'}`);
    console.log(`👤 Active Character Subscriptions: ${this.stats.subscriptions.characters.join(', ') || 'None'}`);
    console.log(`❌ Errors: ${this.stats.errors.length}`);
    
    if (this.stats.errors.length > 0) {
      console.log('\nError Details:');
      this.stats.errors.forEach((error, i) => {
        console.log(`  ${i + 1}. ${error}`);
      });
    }
    
    return this.stats;
  }
}

// Main validation script
async function main() {
  console.log('🔍 WandererKills WebSocket Validation');
  console.log('=====================================');
  console.log(`Started at: ${new Date().toISOString()}\n`);
  
  const validator = new WebSocketValidator();
  
  try {
    // Connect and join
    await validator.connect();
    await validator.joinChannel();
    
    // Wait for initial data
    console.log('\n⏳ Waiting for initial data (10 seconds)...');
    await new Promise(resolve => setTimeout(resolve, 10000));
    
    // Test subscription management
    const subscriptionResults = await validator.testSubscriptionManagement();
    
    console.log('\n📋 Subscription Test Results:');
    subscriptionResults.forEach(result => {
      const status = result.success ? '✅' : '❌';
      console.log(`  ${status} ${result.test}: ${result.success ? 'Passed' : 'Failed'}`);
    });
    
    // Test load handling
    const loadResults = await validator.testLoadHandling();
    console.log('\n📊 Load Test Results:');
    console.log(`  Connections: ${loadResults.established}/${loadResults.requested}`);
    console.log(`  Success: ${loadResults.success ? '✅ Yes' : '❌ No'}`);
    
    // Wait for more data
    console.log('\n⏳ Monitoring for additional data (10 seconds)...');
    await new Promise(resolve => setTimeout(resolve, 10000));
    
  } catch (error) {
    console.error('\n❌ Validation failed:', error.message);
    validator.stats.errors.push(`Fatal: ${error.message}`);
  } finally {
    // Generate report
    const report = validator.generateReport();
    
    // Clean up
    if (validator.ws && validator.ws.readyState === WebSocket.OPEN) {
      validator.ws.close();
    }
    
    // Overall validation result
    const overallSuccess = report.connected && report.joined && report.errors.length === 0;
    console.log(`\n🏁 Overall Result: ${overallSuccess ? '✅ PASSED' : '❌ FAILED'}`);
    
    process.exit(overallSuccess ? 0 : 1);
  }
}

// Run validation
main().catch(console.error);