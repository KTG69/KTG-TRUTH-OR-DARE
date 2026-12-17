import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import { AccessToken } from 'livekit-server-sdk';

const app = express();
app.use(cors());
app.use(express.json());

app.get('/health', (_req, res) => res.json({ ok: true, service: 'KTG voice token service' }));
app.post('/token', async (req, res) => {
  try {
    const { roomName, participantName } = req.body ?? {};
    if (!roomName || !participantName) return res.status(400).json({ error: 'roomName and participantName are required' });
    if (!process.env.LIVEKIT_URL || !process.env.LIVEKIT_API_KEY || !process.env.LIVEKIT_API_SECRET) return res.status(503).json({ error: 'Voice service is not configured yet' });
    const token = new AccessToken(process.env.LIVEKIT_API_KEY, process.env.LIVEKIT_API_SECRET, { identity: String(participantName).slice(0, 64), ttl: '1h' });
    token.addGrant({ roomJoin: true, room: String(roomName).slice(0, 64), canPublish: true, canSubscribe: true });
    res.json({ serverUrl: process.env.LIVEKIT_URL, token: await token.toJwt() });
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: 'Could not create voice token' });
  }
});

const port = Number(process.env.PORT || 3000);
app.listen(port, () => console.log(`KTG token server listening on ${port}`));
