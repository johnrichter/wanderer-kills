// Simple WebSocket test script for WandererKills
const WebSocket = require('ws');

const serverUrl = 'ws://localhost:4004/socket/websocket';
const client_identifier = 'test-client-' + Date.now();

console.log('🚀 Starting WebSocket test...');
console.log(`Connecting to: ${serverUrl}`);
console.log(`Client ID: ${client_identifier}`);

const ws = new WebSocket(serverUrl, {
  headers: {
    'User-Agent': 'WebSocket-Test-Client/1.0'
  }
});

let messageCount = 0;
let joinRef = 1;
let heartbeatInterval;

// Helper to format Phoenix messages
function makePhoenixMessage(topic, event, payload, ref) {
  return JSON.stringify([
    ref || null,     // join_ref
    ref || joinRef,  // ref
    topic,           // topic
    event,           // event
    payload          // payload
  ]);
}

ws.on('open', () => {
  console.log('✅ Connected to WebSocket server');
  
  // Join the killmails:lobby channel
  const joinPayload = {
    systems: [30000142, 30002187],  // Jita and Amarr
    character_ids: [],
    preload: {
      enabled: true,
      since_hours: 1,
      limit_per_system: 5
    }
  };
  
  const joinMessage = makePhoenixMessage('killmails:lobby', 'phx_join', joinPayload, joinRef);
  console.log('\n📤 Sending join request:', joinMessage);
  ws.send(joinMessage);
  
  // Set up heartbeat
  heartbeatInterval = setInterval(() => {
    const heartbeatRef = Date.now();
    const heartbeatMessage = makePhoenixMessage('phoenix', 'heartbeat', {}, heartbeatRef);
    console.log('💓 Sending heartbeat');
    ws.send(heartbeatMessage);
  }, 30000);
});

ws.on('message', (data) => {
  messageCount++;
  
  try {
    const message = JSON.parse(data.toString());
    const [joinRef, ref, topic, event, payload] = message;
    
    console.log(`\n📥 Message #${messageCount}:`);
    console.log(`  Topic: ${topic}`);
    console.log(`  Event: ${event}`);
    
    if (event === 'phx_reply' && payload.status === 'ok') {
      console.log('  ✅ Join successful!');
      console.log('  Subscription ID:', payload.response?.subscription_id);
      console.log('  Subscribed Systems:', payload.response?.subscribed_systems);
      
      // Test subscription management after join
      setTimeout(() => testSubscriptionManagement(), 2000);
    } else if (event === 'killmail_update') {
      console.log(`  🎯 Killmail update for system ${payload.system_id}`);
      console.log(`  Killmails received: ${payload.killmails?.length || 0}`);
      console.log(`  Preload: ${payload.preload}`);
    } else if (event === 'phx_error') {
      console.log('  ❌ Error:', payload);
    } else {
      console.log('  Payload:', JSON.stringify(payload).substring(0, 200));
    }
  } catch (e) {
    console.error('Failed to parse message:', e.message);
  }
});

ws.on('error', (error) => {
  console.error('❌ WebSocket error:', error.message);
});

ws.on('close', (code, reason) => {
  console.log(`\n🔌 WebSocket closed. Code: ${code}, Reason: ${reason}`);
  clearInterval(heartbeatInterval);
});

// Test subscription management
function testSubscriptionManagement() {
  console.log('\n🧪 Testing subscription management...');
  
  // Get current status
  const statusRef = Date.now();
  const statusMessage = makePhoenixMessage('killmails:lobby', 'get_status', {}, statusRef);
  console.log('📤 Getting subscription status...');
  ws.send(statusMessage);
  
  // Add a new system
  setTimeout(() => {
    const addRef = Date.now();
    const addMessage = makePhoenixMessage('killmails:lobby', 'subscribe_systems', {
      systems: [30000144]  // Dodixie
    }, addRef);
    console.log('\n📤 Adding system subscription (Dodixie)...');
    ws.send(addMessage);
  }, 1000);
  
  // Add character subscription
  setTimeout(() => {
    const charRef = Date.now();
    const charMessage = makePhoenixMessage('killmails:lobby', 'subscribe_characters', {
      character_ids: [95465499]  // Example character
    }, charRef);
    console.log('\n📤 Adding character subscription...');
    ws.send(charMessage);
  }, 2000);
  
  // Remove a system
  setTimeout(() => {
    const removeRef = Date.now();
    const removeMessage = makePhoenixMessage('killmails:lobby', 'unsubscribe_systems', {
      systems: [30000142]  // Remove Jita
    }, removeRef);
    console.log('\n📤 Removing system subscription (Jita)...');
    ws.send(removeMessage);
  }, 3000);
}

// Keep the script running
setTimeout(() => {
  console.log('\n✅ Test completed. Closing connection...');
  ws.close();
  process.exit(0);
}, 30000);

console.log('\n⏳ Test will run for 30 seconds...');