const SPAM_TERMS = [
  'fuck',
  'fucking',
  'fucked',
  'shit',
  'bullshit',
  'bitch',
  'bastard',
  'asshole',
  'motherfucker',
  'chutiya',
  'chutiye',
  'chutya',
  'chootiya',
  'madarchod',
  'maderchod',
  'behenchod',
  'bhenchod',
  'behanchod',
  'harami',
  'kamina',
  'kameena',
  'kamine',
  'jahil',
  'jaahil',
  'bewaqoof',
  'bewakoof',
];

const SPAM_PHRASES = [
  'you idiot',
  'you are an idiot',
  'you are stupid',
  'you stupid',
  'idiot driver',
  'stupid driver',
  'shut up',
  'go to hell',
  'get lost',
  'tum pagal ho',
  'tu pagal hai',
  'tum bewakoof ho',
  'tu jahil hai',
  'gadha kahin ka',
  'kutta kahin ka',
  'beghairat insaan',
];

const URGENT_PHRASES = [
  'accident',
  'crash',
  'collision',
  'hit and run',
  'vehicle theft',
  'car theft',
  'bike theft',
  'stolen vehicle',
  'car stolen',
  'vehicle stolen',
  'bike stolen',
  'stolen',
  'theft',
  'car chori',
  'gari chori',
  'gaari chori',
  'meri car chori',
  'road blockage',
  'road blocked',
  'blocked road',
  'road is blocked',
  'blocking traffic',
  'blocking the road',
  'traffic blocked',
  'trapped',
  'someone is hurt',
  'someone injured',
  'need ambulance',
  'call ambulance',
  'car on fire',
  'car is on fire',
  'vehicle on fire',
  'engine fire',
  'emergency',
  'sos',
  'accident ho gaya',
  'accident hogaya',
  'gaari ka accident',
  'gari ka accident',
  'meri gaari chori ho gayi',
  'gaari chori ho gayi',
  'gari chori ho gai',
  'raasta block hai',
  'rasta block hai',
  'road band hai',
  'raasta band hai',
  'koi phans gaya',
  'main phans gaya',
  'madad chahiye abhi',
];

const NEGATIONS = new Set([
  'not',
  'no',
  'never',
  'isnt',
  'wasnt',
  'arent',
  'werent',
  'dont',
  'doesnt',
  'didnt',
  'cant',
  'cannot',
  'without',
]);

const IMMEDIATE_ASSISTANCE_WORDS = new Set([
  'help',
  'assistance',
  'madad',
]);

const IMMEDIACY_WORDS = new Set([
  'now',
  'immediately',
  'asap',
  'urgent',
  'urgently',
  'abhi',
  'foran',
  'jaldi',
]);

function normalizeText(text) {
  if (typeof text !== 'string') {
    throw new TypeError('Message text must be a string.');
  }
  return text
    .normalize('NFKC')
    .toLowerCase()
    .replace(/['’]/g, '')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/[^a-z0-9]+/g, ' ')
    .trim()
    .split(/\s+/)
    .filter(Boolean);
}

function isNegated(tokens, start) {
  return tokens
    .slice(Math.max(0, start - 3), start)
    .some((token) => NEGATIONS.has(token));
}

function containsPhraseNear(tokens, phrase, targetStart, targetLength) {
  const phraseTokens = normalizeText(phrase);
  for (let start = 0; start <= tokens.length - phraseTokens.length; start += 1) {
    const end = start + phraseTokens.length;
    const nearTarget = start <= targetStart + targetLength + 4
      && end >= targetStart - 4;
    if (
      nearTarget
      && phraseTokens.every((token, offset) => tokens[start + offset] === token)
    ) {
      return true;
    }
  }
  return false;
}

function findPhrase(tokens, phrases) {
  for (const phrase of phrases) {
    const phraseTokens = normalizeText(phrase);
    for (let start = 0; start <= tokens.length - phraseTokens.length; start += 1) {
      if (
        phraseTokens.every((token, offset) => tokens[start + offset] === token)
        && !isNegated(tokens, start)
      ) {
        return phrase;
      }
    }
  }
  return null;
}

function findUrgentPhrase(tokens) {
  for (const phrase of URGENT_PHRASES) {
    const phraseTokens = normalizeText(phrase);
    for (let start = 0; start <= tokens.length - phraseTokens.length; start += 1) {
      if (
        phraseTokens.every((token, offset) => tokens[start + offset] === token)
        && !isNegated(tokens, start)
        && !isHypotheticalEmergency(tokens, phrase, start, phraseTokens.length)
      ) {
        return phrase;
      }
    }
  }
  return null;
}

function hasImmediateAssistance(tokens) {
  for (let index = 0; index < tokens.length; index += 1) {
    if (!IMMEDIATE_ASSISTANCE_WORDS.has(tokens[index]) || isNegated(tokens, index)) {
      continue;
    }
    const end = Math.min(tokens.length, index + 5);
    for (let next = index + 1; next < end; next += 1) {
      if (
        IMMEDIACY_WORDS.has(tokens[next])
        && !isNegated(tokens, next)
        && !tokens.slice(index + 1, next).some((token) => NEGATIONS.has(token))
      ) {
        return true;
      }
    }
  }
  return false;
}

function isHypotheticalEmergency(tokens, phrase, start, phraseLength) {
  if (phrase === 'crash' && (
    containsPhraseNear(tokens, 'crash course', start, phraseLength)
    || containsPhraseNear(tokens, 'crash test', start, phraseLength)
  )) {
    return true;
  }
  const hypotheticalContexts = [
    'in a movie',
    'in the movie',
    'in a film',
    'in the film',
    'movie scene',
    'film scene',
    'fictional accident',
    'video game',
    'game scene',
  ];
  return ['accident', 'crash', 'collision'].includes(phrase)
    && hypotheticalContexts.some((context) => (
      containsPhraseNear(tokens, context, start, phraseLength)
    ));
}

class MessageClassificationService {
  classify(text) {
    const tokens = normalizeText(text);

    // Priority is SPAM > URGENT > NORMAL so abuse is not hidden by emergency wording.
    if (findPhrase(tokens, SPAM_TERMS) || findPhrase(tokens, SPAM_PHRASES)) {
      return {
        category: 'spam',
        confidence: 0.98,
        reason: 'Contains abusive or insulting language.',
      };
    }

    if (findUrgentPhrase(tokens)) {
      return {
        category: 'urgent',
        confidence: 0.96,
        reason: 'Vehicle emergency indicators detected.',
      };
    }
    if (hasImmediateAssistance(tokens)) {
      return {
        category: 'urgent',
        confidence: 0.91,
        reason: 'Immediate assistance requested.',
      };
    }

    return {
      category: 'normal',
      confidence: 0.76,
      reason: 'No abusive or urgent indicators detected.',
    };
  }
}

module.exports = { MessageClassificationService };
